output "account_id" {
  description = "The AWS account id used for creating resources."
  value       = data.aws_caller_identity.current.account_id
}

output "backup_vault" {
  description = "Name of the AWS Backup vault managed by terraform, null if no backup is enabled."
  value       = one(aws_backup_vault.backup[*].name)
}

output "database_identifiers" {
  description = "Identifiers of the databases from all instances."
  value       = module.simphera_common[*].database_identifier
}

output "database_endpoint" {
  description = "Endpoint of the shareddatabase"
  value       = module.simphera_common[*].database_endpoint
}

output "managed_buckets" {
  description = "S3 buckets managed by terraform."
  value       = local.managed_buckets
}

output "eks_cluster_id" {
  description = "Amazon EKS Cluster Name"
  value       = module.eks.eks_cluster_id
}

output "opensearch_domain_endpoint" {
  description = "OpenSearch Domain endpoint of data management"
  value       = module.data_management[*].opensearch_domain_endpoint
}

output "data_management_buckets_service_account" {
  description = "K8s service account name with access to the data management buckets"
  value       = module.data_management[*].data_management_buckets_service_account
}
