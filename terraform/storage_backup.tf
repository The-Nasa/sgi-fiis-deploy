# --- Amazon S3: Almacenamiento de archivos subidos (reemplaza volumen local uploads_data) ---
resource "aws_s3_bucket" "uploads" {
  bucket        = "${local.name_prefix}-uploads-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.environment != "prod"
}

resource "aws_s3_bucket_public_access_block" "uploads" {
  bucket = aws_s3_bucket.uploads.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "uploads" {
  bucket = aws_s3_bucket.uploads.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "uploads" {
  bucket = aws_s3_bucket.uploads.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.main.arn
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

# Política del bucket S3: exige transporte HTTPS (T5/PC-05) y cifrado SSE-KMS en subidas (R3/PC-06)
data "aws_iam_policy_document" "uploads_policy" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.uploads.arn,
      "${aws_s3_bucket.uploads.arn}/*"
    ]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid       = "DenyUnencryptedOrNonKmsUploads"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.uploads.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms"]
    }
  }
}

resource "aws_s3_bucket_policy" "uploads" {
  bucket = aws_s3_bucket.uploads.id
  policy = data.aws_iam_policy_document.uploads_policy.json

  depends_on = [aws_s3_bucket_public_access_block.uploads]
}

# --- Amazon DynamoDB (Opcional, según diagrama para datos NoSQL / auditoría) ---
resource "aws_dynamodb_table" "events" {
  count = var.enable_dynamodb ? 1 : 0

  name         = "${local.name_prefix}-events"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"
  range_key    = "sk"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.main.arn
  }
}

# --- AWS Backup: Respaldo centralizado diario de Amazon RDS ---
resource "aws_backup_vault" "main" {
  count = var.enable_aws_backup ? 1 : 0

  name        = "${local.name_prefix}-backup-vault"
  kms_key_arn = aws_kms_key.main.arn
}

resource "aws_backup_plan" "daily" {
  count = var.enable_aws_backup ? 1 : 0

  name = "${local.name_prefix}-daily-backup"

  rule {
    rule_name         = "daily-rds-snapshot"
    target_vault_name = aws_backup_vault.main[0].name
    schedule          = "cron(0 5 * * ? *)" # Todos los días 05:00 UTC

    lifecycle {
      delete_after = var.environment == "prod" ? 30 : 7
    }
  }
}

resource "aws_iam_role" "aws_backup" {
  count = var.enable_aws_backup ? 1 : 0
  name  = "${local.name_prefix}-backup-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "backup.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "aws_backup" {
  count      = var.enable_aws_backup ? 1 : 0
  role       = aws_iam_role.aws_backup[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_backup_selection" "rds" {
  count = var.enable_aws_backup ? 1 : 0

  name         = "${local.name_prefix}-rds-selection"
  iam_role_arn = aws_iam_role.aws_backup[0].arn
  plan_id      = aws_backup_plan.daily[0].id

  resources = [
    module.rds.db_instance_arn
  ]
}
