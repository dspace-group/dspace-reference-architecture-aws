locals {
  # Network
  create_vpc = var.vpc.id == null
  vpc_id     = local.create_vpc ? module.vpc[0].vpc_id : var.vpc.id
  vpc_cidr   = local.create_vpc ? module.vpc[0].vpc_cidr_block : data.aws_vpc.preconfigured[0].cidr_block

  lookup_private_subnets = !local.create_vpc && var.vpc.private_subnets_ids == null
  lookup_public_subnets  = !local.create_vpc && var.vpc.public_subnets_ids == null

  private_subnets_ids = local.create_vpc ? module.vpc[0].private_subnets : (local.lookup_private_subnets ? data.aws_subnets.private[0].ids : var.vpc.private_subnets_ids)
  public_subnets_ids  = local.create_vpc ? module.vpc[0].public_subnets : (local.lookup_public_subnets ? data.aws_subnets.public[0].ids : var.vpc.public_subnets_ids)

  # EKS
  eks_cluster_name = var.infrastructure_name

  # KMS
  kms_cloudwatch_key_arn = var.aws_managed_kms ? null : aws_kms_key.cloudwatch_log_group[0].arn

  # AWS Context
  aws_context = {
    caller_identity_account_id = data.aws_caller_identity.current.account_id
    partition_dns_suffix       = data.aws_partition.current.dns_suffix
    partition                  = data.aws_partition.current.partition
    region_name                = data.aws_region.current.region
    iam_issuer_arn             = data.aws_iam_session_context.current.issuer_arn
  }

  # S3
  managed_buckets   = flatten([aws_s3_bucket.logs_bucket.bucket, module.data_management[*].buckets])
  s3_ssl_policy     = jsondecode(templatefile("${path.module}/templates/s3_ssl_policy.json", { bucket = aws_s3_bucket.logs_bucket.bucket }))
  s3_logging_policy = jsondecode(templatefile("${path.module}/templates/s3_log_policy.json", { bucket = aws_s3_bucket.logs_bucket.bucket, account_id = local.aws_context.caller_identity_account_id }))
  log_bucket_policy = {
    Version   = "2012-10-17"
    Statement = concat(local.s3_ssl_policy.Statement, local.s3_logging_policy.Statement)
  }

  # Backup
  pvc_backup_tag = { key = "simphera-backup", value = "${var.infrastructure_name}-pvc" }
  data_management_buckets = [
    for b in var.data_management.buckets : merge(b, {
      noncurrent_version_expiration_days = b.noncurrent_version_expiration_days != null ? b.noncurrent_version_expiration_days : (b.backup.enable ? b.backup.retention_days : null)
    })
  ]
  backup_rds_enabled = var.database.backup.enable && length(module.simphera_common) > 0
  backup_buckets     = var.data_management.enable ? { for b in var.data_management.buckets : b.name => b.backup if b.create && b.backup.enable } : {}
  backup_pvc_enabled = var.data_management.enable && var.data_management.pvc_backup.enable
  backup_enabled     = local.backup_rds_enabled || length(local.backup_buckets) > 0 || local.backup_pvc_enabled
  backup_name        = "${var.infrastructure_name}-backup"
  backup_partition   = local.aws_context.partition

  # License server
  license_server_identifier  = "${var.infrastructure_name}-license-server"
  license_server_bucket_name = "${local.license_server_identifier}-bucket"

  # Patching
  patching_identifier = "${var.infrastructure_name}-patching"

  # Node groups
  gpu_node_groups = var.eks.enable_gpu_node_groups ? {
    for k, v in var.eks.gpu_node_groups : k => merge(v, {
      k8s_labels    = merge(v.k8s_labels, { "gpu-driver" = v.driver_version })
      custom_ami_id = data.aws_ami.gpu_ami[0].image_id
    })
  } : {}
  gpu_driver_versions = distinct(flatten([for g in local.gpu_node_groups : g.driver_version]))
  gpu_node_tolerations = [
    for t in distinct(flatten([for g in local.gpu_node_groups : g.k8s_taints])) : {
      key      = t.key
      operator = "Equal"
      value    = t.value
      effect   = { NO_SCHEDULE = "NoSchedule", NO_EXECUTE = "NoExecute", PREFER_NO_SCHEDULE = "PreferNoSchedule" }[t.effect]
    }
  ]
  all_node_groups = merge(
    { for k, v in var.eks.node_groups : k => merge(v, { subnet_ids = local.private_subnets_ids }) },
    { for k, v in local.gpu_node_groups : k => merge(v, { subnet_ids = local.private_subnets_ids }) },
  )
  data_management_node_role_names = {
    for k, v in local.all_node_groups : k => module.eks.node_groups[k].nodegroup_role_id
    if try(v.k8s_labels["product"], null) == "data_management"
  }

  # Common module control
  create_simphera_common = anytrue([var.data_management.enable])
}
