resource "aws_kms_key" "backup" {
  count               = local.backup_enabled && !var.aws_managed_kms ? 1 : 0
  description         = "KMS key used to encrypt the AWS Backup vault of infrastructure ${var.infrastructure_name}"
  enable_key_rotation = true
  tags                = var.tags
}

resource "aws_backup_vault" "backup" {
  count       = local.backup_enabled ? 1 : 0
  name        = local.backup_name
  kms_key_arn = var.aws_managed_kms ? null : aws_kms_key.backup[0].arn
  tags        = var.tags
}

resource "aws_iam_role" "backup" {
  count = local.backup_enabled ? 1 : 0
  name  = local.backup_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "backup" {
  for_each = local.backup_enabled ? toset([
    "service-role/AWSBackupServiceRolePolicyForBackup",
    "service-role/AWSBackupServiceRolePolicyForRestores",
    "AWSBackupServiceRolePolicyForS3Backup",
    "AWSBackupServiceRolePolicyForS3Restore",
  ]) : toset([])
  role       = aws_iam_role.backup[0].name
  policy_arn = "arn:${local.backup_partition}:iam::aws:policy/${each.value}"
}

resource "aws_iam_role_policy" "backup_kms" {
  count = local.backup_enabled && !var.aws_managed_kms ? 1 : 0
  name  = "vault-kms-access"
  role  = aws_iam_role.backup[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey", "kms:CreateGrant"]
      Resource = aws_kms_key.backup[0].arn
    }]
  })
}

# RDS
resource "aws_backup_plan" "rds" {
  count = local.backup_rds_enabled ? 1 : 0
  name  = "${local.backup_name}-rds"
  rule {
    rule_name         = "rds"
    target_vault_name = aws_backup_vault.backup[0].name
    schedule          = var.database.backup.schedule
    start_window      = var.database.backup.start_window_minutes
    lifecycle {
      delete_after = var.database.backup.retention_days
    }
  }
  tags = var.tags
}

resource "aws_backup_selection" "rds" {
  count        = local.backup_rds_enabled ? 1 : 0
  name         = "rds"
  plan_id      = aws_backup_plan.rds[0].id
  iam_role_arn = aws_iam_role.backup[0].arn
  resources    = [module.simphera_common[0].database_arn]
}

# S3 buckets
resource "aws_backup_plan" "s3" {
  for_each = local.backup_buckets
  name     = "${local.backup_name}-s3-${each.key}"
  rule {
    rule_name         = "s3"
    target_vault_name = aws_backup_vault.backup[0].name
    schedule          = each.value.schedule
    start_window      = each.value.start_window_minutes
    lifecycle {
      delete_after = each.value.retention_days
    }
  }
  tags = var.tags
}

resource "aws_backup_selection" "s3" {
  for_each     = local.backup_buckets
  name         = "s3-${each.key}"
  plan_id      = aws_backup_plan.s3[each.key].id
  iam_role_arn = aws_iam_role.backup[0].arn
  resources    = ["arn:${local.backup_partition}:s3:::${each.key}"]
  depends_on   = [module.data_management, aws_iam_role_policy_attachment.backup]
}

# EBS volumes of PVCs created with the storage class gp3-backup
resource "aws_backup_plan" "pvc" {
  count = local.backup_pvc_enabled ? 1 : 0
  name  = "${local.backup_name}-pvc"
  rule {
    rule_name         = "pvc"
    target_vault_name = aws_backup_vault.backup[0].name
    schedule          = var.data_management.pvc_backup.schedule
    start_window      = var.data_management.pvc_backup.start_window_minutes
    lifecycle {
      delete_after = var.data_management.pvc_backup.retention_days
    }
  }
  tags = var.tags
}

resource "aws_backup_selection" "pvc" {
  count        = local.backup_pvc_enabled ? 1 : 0
  name         = "pvc"
  plan_id      = aws_backup_plan.pvc[0].id
  iam_role_arn = aws_iam_role.backup[0].arn
  resources    = ["arn:${local.backup_partition}:ec2:*:*:volume/*"]
  condition {
    string_equals {
      key   = "aws:ResourceTag/${local.pvc_backup_tag.key}"
      value = local.pvc_backup_tag.value
    }
  }
}
