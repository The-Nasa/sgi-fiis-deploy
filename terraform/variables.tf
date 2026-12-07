variable "project_name" {
  description = "Nombre base del proyecto usado para nombrar recursos AWS"
  type        = string
  default     = "sgi-fiis"
}

variable "environment" {
  description = "Ambiente de despliegue (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "Región de AWS donde se desplegará la infraestructura"
  type        = string
  default     = "us-east-1"
}

# --- Red (VPC Multi-AZ) ---
variable "vpc_cidr" {
  description = "Bloque CIDR principal de la VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "single_nat_gateway" {
  description = "true = 1 NAT Gateway (más económico para dev); false = 1 NAT por AZ (Alta Disponibilidad prod)"
  type        = bool
  default     = true
}

# --- Amazon EKS ---
variable "eks_cluster_version" {
  description = "Versión de Kubernetes para Amazon EKS"
  type        = string
  default     = "1.31"
}

variable "eks_node_instance_types" {
  description = "Tipos de instancia EC2 para el Managed Node Group de EKS"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "eks_node_min_size" {
  description = "Número mínimo de nodos EC2 en el Auto Scaling Group de EKS"
  type        = number
  default     = 2
}

variable "eks_node_desired_size" {
  description = "Número deseado de nodos EC2 en EKS"
  type        = number
  default     = 2
}

variable "eks_node_max_size" {
  description = "Número máximo de nodos EC2 en EKS"
  type        = number
  default     = 4
}

# --- Amazon RDS (PostgreSQL 15) ---
variable "db_name" {
  description = "Nombre de la base de datos PostgreSQL"
  type        = string
  default     = "db_fiis_investigacion"
}

variable "db_username" {
  description = "Usuario administrador de PostgreSQL"
  type        = string
  default     = "sgi_admin"
}

variable "rds_instance_class" {
  description = "Clase de instancia RDS"
  type        = string
  default     = "db.t4g.micro"
}

variable "rds_allocated_storage" {
  description = "Almacenamiento inicial de RDS en GB"
  type        = number
  default     = 20
}

variable "rds_multi_az" {
  description = "Habilitar despliegue Multi-AZ en RDS (réplica síncrona en AZ2)"
  type        = bool
  default     = false
}

variable "rds_create_read_replica" {
  description = "Crear una réplica de lectura adicional de RDS en AZ2"
  type        = bool
  default     = false
}

# --- Almacenamiento, NoSQL y Respaldos ---
variable "enable_dynamodb" {
  description = "Crear tabla DynamoDB opcional (ej. auditoría / sesiones / eventos)"
  type        = bool
  default     = false
}

variable "enable_aws_backup" {
  description = "Habilitar plan de respaldo automático con AWS Backup"
  type        = bool
  default     = true
}

# --- Edge: Route 53 + CloudFront (Opcional) ---
variable "domain_name" {
  description = "Dominio público (ej. sgi.miuniversidad.edu.pe). Déjalo vacío para usar solo el DNS del ALB"
  type        = string
  default     = ""
}

variable "route53_zone_id" {
  description = "ID de la Hosted Zone en Route 53 (requerido solo si domain_name no está vacío)"
  type        = string
  default     = ""
}

variable "alb_dns_name" {
  description = "DNS del ALB creado por Kubernetes Ingress (completar en una segunda pasada si usas CloudFront + Route 53)"
  type        = string
  default     = ""
}

# --- CI/CD GitHub Actions OIDC ---
variable "github_repo" {
  description = "Repositorio de GitHub en formato 'owner/repo' autorizado para desplegar vía OIDC"
  type        = string
  default     = "The-Nasa/sgi-fiis-deploy"
}

variable "create_github_oidc_provider" {
  description = "Crear el proveedor OIDC de GitHub en IAM (pon false si ya existe uno en tu cuenta AWS)"
  type        = bool
  default     = true
}
