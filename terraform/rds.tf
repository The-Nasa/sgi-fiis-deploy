# Security Group para Amazon RDS: acepta tráfico PostgreSQL (5432) SOLO desde los nodos de EKS
resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds-sg"
  description = "Acceso PostgreSQL exclusivamente desde los nodos de Amazon EKS"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "PostgreSQL desde nodos EKS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [module.eks.node_security_group_id]
  }

  egress {
    description = "Salida restringida a la VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = {
    Name = "${local.name_prefix}-rds-sg"
  }
}

# Amazon RDS PostgreSQL 15 en Subredes Privadas de Datos (con soporte Multi-AZ)
module "rds" {
  source  = "terraform-aws-modules/rds/aws"
  version = "~> 6.10"

  identifier = "${local.name_prefix}-postgres"

  engine               = "postgres"
  engine_version       = "15"
  family               = "postgres15"
  major_engine_version = "15"
  instance_class       = var.rds_instance_class

  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_allocated_storage * 4
  storage_encrypted     = true
  kms_key_id            = aws_kms_key.main.arn

  db_name                     = var.db_name
  username                    = var.db_username
  password                    = random_password.db_password.result
  manage_master_user_password = false
  port                        = 5432

  multi_az               = var.rds_multi_az
  db_subnet_group_name   = module.vpc.database_subnet_group_name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false

  backup_retention_period = var.environment == "prod" ? 14 : 1
  skip_final_snapshot     = var.environment != "prod"
  deletion_protection     = var.environment == "prod"

  performance_insights_enabled = true
  enabled_cloudwatch_logs_exports = [
    "postgresql",
    "upgrade"
  ]

  parameters = [
    {
      name         = "rds.force_ssl"
      value        = "1"
      apply_method = "pending-reboot"
    }
  ]
}

# Réplica de lectura opcional en AZ2 (como en el diagrama para cargas de lectura / reportes)
resource "aws_db_instance" "read_replica" {
  count = var.rds_create_read_replica ? 1 : 0

  identifier             = "${local.name_prefix}-postgres-replica"
  replicate_source_db    = module.rds.db_instance_identifier
  instance_class         = var.rds_instance_class
  availability_zone      = local.azs[1]
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  storage_encrypted      = true
  kms_key_id             = aws_kms_key.main.arn
  skip_final_snapshot    = var.environment != "prod"

  tags = {
    Name = "${local.name_prefix}-postgres-replica"
  }
}
