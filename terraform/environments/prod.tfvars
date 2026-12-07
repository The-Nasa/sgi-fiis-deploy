# Perfil de Alta Disponibilidad Multi-AZ (replica 1:1 el diagrama completo de AWS)
project_name = "sgi-fiis"
environment  = "prod"
aws_region   = "us-east-1"

# 1 NAT Gateway por cada Zona de Disponibilidad (AZ1 y AZ2)
single_nat_gateway = false

# EKS Multi-AZ con Auto Scaling Group de nodos
eks_cluster_version     = "1.31"
eks_node_instance_types = ["t3.large"]
eks_node_min_size       = 2
eks_node_desired_size   = 3
eks_node_max_size       = 6

# RDS PostgreSQL 15 Multi-AZ + Réplica de lectura en AZ2
rds_instance_class      = "db.t4g.medium"
rds_allocated_storage   = 50
rds_multi_az            = true
rds_create_read_replica = true

enable_dynamodb   = true
enable_aws_backup = true

# Completa con tu dominio y Hosted Zone de Route 53
domain_name     = ""
route53_zone_id = ""
alb_dns_name    = ""

github_repo                 = "The-Nasa/sgi-fiis-deploy"
create_github_oidc_provider = false
