# Perfil económico para pruebas / laboratorio (misma arquitectura, menor costo fijo)
project_name = "sgi-fiis"
environment  = "dev"
aws_region   = "us-east-1"

# 1 NAT Gateway compartido para ahorrar ~US$32/mes en pruebas
single_nat_gateway = true

# EKS con 2 nodos pequeños (uno por AZ)
eks_cluster_version     = "1.31"
eks_node_instance_types = ["m7i-flex.large"]
eks_node_min_size       = 2
eks_node_desired_size   = 2
eks_node_max_size       = 3

# RDS Single-AZ económico
rds_instance_class      = "db.t4g.micro"
rds_allocated_storage   = 20
rds_multi_az            = false
rds_create_read_replica = false

enable_dynamodb   = false
enable_aws_backup = true

# Opcional: completa solo si tienes dominio en Route 53
domain_name     = ""
route53_zone_id = ""
alb_dns_name    = "k8s-sgifiis-sgifiisi-78d5a5e9c4-2013837172.us-east-1.elb.amazonaws.com"

github_repo                 = "The-Nasa/sgi-fiis-deploy"
create_github_oidc_provider = false
