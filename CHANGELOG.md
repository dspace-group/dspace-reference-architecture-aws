## v0.13.8

- Fix conflicting expiration settings in SIMPHERA S3 bucket lifecycle rules

## v0.13.7

- Add schedule to SIMPHERA backup-plan rule
- Add optional S3 mounts for SIMPHERA pods
- Add service account with S3 access for executoragentlinuxsubjob
- Add S3 CORS rules option
- Add option to add custom EKS nodepools

## v0.13.6

- Update providers version
- Change gavinbunney/kubectl with hashicorp-oss/kubectl

## v0.13.5

- Add kubernetes events to Cloudwatch dashboards
- Update kubernetes version to 1.36

## v0.13.4

- Use correct input variable in k8s_eks_addons module for `s3_csi_config`
- Fix parameters for gp3 storageClass

## v0.13.3

- Allow adding or overriding single values for NVidiaGPU Operator chart.

## v0.13.2

- Update default version of NVidia GPU Operator from `v24.9.0` to `v26.3.2` for compatibility with Ubuntu `24.04`.
- Update default version of NVidia GPU driver from `550.90.07` to `595.71.05` as required for AURELION `26.2`.

## v0.13.1

- Fix version constraint of the security_group module from "~> 4" to "~> 5.0"

## v0.13.0

- Update Traefik version to 40.2.0

## v0.12.0

- Add Cloudwatch dashboards configurations

## v0.11.1

- Removed TLSStore resource from ref.arch
- Added seperate chain_mode boolean to deploy Traefik and Nginx in chain mode

## v0.11.0

- Added support for Traefik ingress controller in chaining mode
- Add variable to make vpc-cni configurable

## v0.10.0

- Add CORS to s3 bucket for Simphera URL
- Add lifecycle policy for Simphera S3 bucket
- Add amazon-cloudwatch-observability addon

## v0.9.0

- Implemented optional creation of "minio-irsa" K8s service account
- Added creation of 'simphera-irsa' and 'executoragentlinux-irsa' K8s service accounts
- Update kubernetes version to 1.34

## v0.8.0

- Updated autoscaler chart
- Added permission for autoscaling
- Changed device name for larger volume
- Added option to select AmazonLinux 2023 or Bottlerocket AMI type for default and execution nodes groups
- Added possibility to use AWS managed KMS keys

## v0.7.0

- Added IVS authentication postgresql database

## v0.6.0

- Added option to use SPOT instances for execution nodes.
- Implement optional creation of IVS buckets
- Added support for usage of different subnet list for EKS API

## v0.5.0

- Implemented deployment of an OpenSearch Domain for usage in IVS
- Update default version for helm chart of `ingress-nginx` to `4.12.1` (controller version `1.12.1`)
- Increase required terraform version to 1.9.0
- Added optional creation of Windows based node group `winexecnode`
- Added IVS related ingress rules to license server

## v0.4.0

- Implemented initial support for IVS.
- replaced terraform-aws-eks-blueprints for the `eks` module with custom implementation of module `modules/eks`

## v0.3.0

- replaced terraform-aws-eks-blueprint addon ingress-nginx with module `modules/k8s_eks_addons/ingress-nginx.tf`
- replaced terraform-aws-eks-blueprint addon cluster-autoscaler with module `modules/k8s_eks_addons/cluster-autoscaler.tf`
- replaced terraform-aws-eks-blueprint addon coredns with module `modules/k8s_eks_addons/coredns.tf`
- replaced terraform-aws-eks-blueprint addon efs csi driver with module `modules/k8s_eks_addons/efs-csi.tf`
- replaced terraform-aws-eks-blueprint addon kube_proxy with module `modules/k8s_eks_addons/kube-proxy.tf`
- replaced terraform-aws-eks-blueprint addon ebs-csi-driver with module `modules/k8s_eks_addons/ebs-csi.tf`
- replaced terraform-aws-eks-blueprint addon vpc-cni with module `modules/k8s_eks_addons/vpc-cni.tf`
- added addon aws-mountpoint-s3-csi-driver with module `modules/k8s_eks_addons/s3-csi.tf`
- replaced terraform-aws-eks-blueprint addon aws-load-balancer-controller with module `modules/k8s_eks_addons/aws-load-balancer-controller.tf`

## v0.2.0

- added option to use preconfigured VPC and subnets, in case of customers who
want to manage network infrastructure themselves. You need to set ID of
preconfigured VPC: if proper tagging is used on subnets, subnet IDs will be
filtered out from given VPC ID. If no proper tagging is used on subnets, you
need to supply IDs of preconfigured subnets. If no VPC ID is given, VPC and
subnets will be created instead (default behaviour).
- There is now a separate security group for the license server
- CodeMeter runtime is now automatically installed and license server is
configured as network server
- Disk size is now modifiable for not only RDS but all EKS nodes.
- Instance type list is now fixed with the selected instance types that are
compatible with k8s and workload (e.g. cpu type, cpu and memory requests;
16 Cores, 64 GiB). The list is ordered in such a way, so that the most cost
efficient EC2 instance type is selected first.
- RDS DB subnet group is now using VPC private subnets, instead of separate,
private DB subnets. Please check MAINTENANCE.md document on procedure how to
migrate existing deployments.
- Enabled usage of pull through cache in ECR

## v0.1.0

Initial release of reference architecture
