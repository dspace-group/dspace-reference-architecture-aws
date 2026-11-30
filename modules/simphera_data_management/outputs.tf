output "opensearch_domain_endpoint" {
  description = "Endpoint of the OpenSearch domain from the SIMPHERA instance."
  value       = try(aws_opensearch_domain.opensearch[0].endpoint, null)
}

output "buckets" {
  description = "List of S3 buckets managed by the data management module."
  value       = [for bucket in aws_s3_bucket.data_management : bucket.bucket]
}

output "data_management_buckets_service_account" {
  description = "K8s service account name with access to the data management buckets."
  value       = local.s3_access_sa_name
}
