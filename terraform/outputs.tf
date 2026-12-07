output "vpc_id" {
  description = "ID de la VPC creada"
  value       = module.vpc.vpc_id
}

output "eks_cluster_name" {
  description = "Nombre del clúster Amazon EKS"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Endpoint del API Server de Amazon EKS"
  value       = module.eks.cluster_endpoint
}

output "kubectl_config_command" {
  description = "Comando para configurar kubectl contra este clúster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "ecr_backend_repository_url" {
  description = "URL del repositorio ECR para el backend Spring Boot"
  value       = aws_ecr_repository.backend.repository_url
}

output "ecr_frontend_repository_url" {
  description = "URL del repositorio ECR para el frontend Vite/Nginx"
  value       = aws_ecr_repository.frontend.repository_url
}

output "rds_endpoint" {
  description = "Endpoint privado de Amazon RDS PostgreSQL (host:puerto)"
  value       = module.rds.db_instance_endpoint
}

output "rds_read_replica_endpoint" {
  description = "Endpoint de la réplica de lectura de RDS (si fue habilitada)"
  value       = try(aws_db_instance.read_replica[0].endpoint, null)
}

output "s3_uploads_bucket_name" {
  description = "Nombre del bucket S3 para archivos subidos"
  value       = aws_s3_bucket.uploads.id
}

output "secrets_manager_secret_name" {
  description = "Nombre del secreto en AWS Secrets Manager para External Secrets"
  value       = aws_secretsmanager_secret.app_secrets.name
}

output "github_actions_role_arn" {
  description = "ARN del rol IAM para configurar en GitHub Secrets (AWS_ROLE_TO_ASSUME)"
  value       = aws_iam_role.github_actions.arn
}

output "acm_certificate_arn" {
  description = "ARN del certificado ACM (si se configuró domain_name)"
  value       = try(aws_acm_certificate.app[0].arn, null)
}

output "cloudfront_domain_name" {
  description = "Dominio de CloudFront (si se configuró domain_name + alb_dns_name)"
  value       = try(aws_cloudfront_distribution.app[0].domain_name, null)
}
