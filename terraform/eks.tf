# Clúster Amazon EKS desplegado en subredes privadas (Multi-AZ)
# Reemplaza la capa EC2 + ECS + Auto Scaling Group del diagrama con Kubernetes gestionado.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = "${local.name_prefix}-eks"
  cluster_version = var.eks_cluster_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Acceso público al API Server (para kubectl y GitHub Actions) + acceso privado interno
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  # Cifrado de secretos de Kubernetes con nuestra llave KMS
  create_kms_key = false
  cluster_encryption_config = {
    provider_key_arn = aws_kms_key.main.arn
    resources        = ["secrets"]
  }

  # Logs del plano de control en Amazon CloudWatch
  cluster_enabled_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  # Permisos de administrador para quien ejecuta Terraform y para GitHub Actions OIDC
  enable_cluster_creator_admin_permissions = true

  access_entries = {
    github_actions = {
      principal_arn = aws_iam_role.github_actions.arn
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  # Add-ons gestionados de EKS (incluye Pod Identity y CloudWatch Observability)
  cluster_addons = {
    coredns = {
      most_recent = true
    }
    kube-proxy = {
      most_recent = true
    }
    vpc-cni = {
      most_recent = true
    }
    eks-pod-identity-agent = {
      most_recent = true
    }
    amazon-cloudwatch-observability = {
      most_recent = true
    }
  }

  # Managed Node Group (Auto Scaling Group EC2 repartido en AZ1 y AZ2)
  eks_managed_node_groups = {
    app_nodes = {
      name           = "${local.name_prefix}-nodes"
      instance_types = var.eks_node_instance_types
      capacity_type  = "ON_DEMAND"

      min_size     = var.eks_node_min_size
      desired_size = var.eks_node_desired_size
      max_size     = var.eks_node_max_size

      subnet_ids = module.vpc.private_subnets

      iam_role_additional_policies = {
        CloudWatchAgentServerPolicy = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
      }
    }
  }
}

# --- EKS Pod Identity + Helm: AWS Load Balancer Controller ---
# Convierte los recursos Ingress de Kubernetes en Application Load Balancers (ALB) en las subredes públicas.
module "aws_lb_controller_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 1.7"

  name = "${local.name_prefix}-aws-lbc"

  attach_aws_lb_controller_policy = true

  associations = {
    lbc = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }
}

resource "helm_release" "aws_load_balancer_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  version    = "1.11.0"

  set {
    name  = "clusterName"
    value = module.eks.cluster_name
  }

  set {
    name  = "region"
    value = var.aws_region
  }

  set {
    name  = "vpcId"
    value = module.vpc.vpc_id
  }

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "aws-load-balancer-controller"
  }

  depends_on = [
    module.eks,
    module.aws_lb_controller_pod_identity
  ]
}

# --- Metrics Server (requerido para HorizontalPodAutoscaler - HPA) ---
resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  version    = "3.12.2"

  depends_on = [module.eks]
}

# --- External Secrets Operator (sincroniza AWS Secrets Manager -> Secrets de Kubernetes) ---
resource "aws_iam_policy" "external_secrets_policy" {
  name        = "${local.name_prefix}-external-secrets-policy"
  description = "Permiso de solo lectura a AWS Secrets Manager para External Secrets Operator"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = [aws_secretsmanager_secret.app_secrets.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [aws_kms_key.main.arn]
      }
    ]
  })
}

module "external_secrets_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 1.7"

  name = "${local.name_prefix}-external-secrets"

  additional_policy_arns = {
    secrets = aws_iam_policy.external_secrets_policy.arn
  }

  associations = {
    eso = {
      cluster_name    = module.eks.cluster_name
      namespace       = "external-secrets"
      service_account = "external-secrets"
    }
  }
}

resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  namespace        = "external-secrets"
  create_namespace = true
  version          = "0.12.1"

  depends_on = [
    module.eks,
    module.external_secrets_pod_identity,
    helm_release.aws_load_balancer_controller
  ]
}

# --- EKS Pod Identity para el Backend de SGI-FIIS (acceso a S3 Uploads y Secrets Manager) ---
resource "aws_iam_policy" "backend_app_policy" {
  name        = "${local.name_prefix}-backend-pod-policy"
  description = "Permisos mínimos para los pods del backend SGI-FIIS (S3 + Secrets Manager + KMS)"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3UploadsAccess"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.uploads.arn,
          "${aws_s3_bucket.uploads.arn}/*"
        ]
      },
      {
        Sid    = "ReadAppSecrets"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = [aws_secretsmanager_secret.app_secrets.arn]
      },
      {
        Sid    = "KmsDecryptAndEncrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey"
        ]
        Resource = [aws_kms_key.main.arn]
      }
    ]
  })
}

module "backend_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 1.7"

  name = "${local.name_prefix}-backend-sa"

  additional_policy_arns = {
    backend = aws_iam_policy.backend_app_policy.arn
  }

  associations = {
    backend = {
      cluster_name    = module.eks.cluster_name
      namespace       = "sgi-fiis"
      service_account = "sgi-fiis-backend"
    }
  }
}
