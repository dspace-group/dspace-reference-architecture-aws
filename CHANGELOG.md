## v1.0.0

- Add initial Terraform configuration with providers, versions, default tags and optional state backend
- Add VPC, networking and VPC flow logging
- Add EKS module with node groups, KMS encryption, OIDC, VPC CNI and CloudWatch log group
- Add EKS addons module: CoreDNS, kube-proxy, EBS/EFS/S3 CSI drivers, cluster autoscaler, AWS load balancer controller, ingress-nginx, Traefik, GPU operator and CloudWatch observability
- Add SIMPHERA common module with PostgreSQL
- Add SIMPHERA data management module with S3 buckets and OpenSearch
- Add license server and patch manager
- Add AWS Backup
- Add CloudWatch dashboards and logging buckets with SSL-only and log policies
- Add variable validations, default values and variable documentation via terraform-docs
- Add outputs
- Add `pre_destroy.ps1` script to clean up resources before destroy
- Add least-permission IAM policy templates for deployment
- Add README, data management architecture diagram, example tfvars/json files and contributing guide
- Add quality gate workflow and update pre-commit hooks
