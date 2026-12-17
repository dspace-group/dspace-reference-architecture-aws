variable "tags" {
  type        = map(string)
  description = "The tags to be added to all resources."
  default     = {}
}

variable "infrastructurename" {
  type        = string
  description = "The name of the infrastructure. e.g. simphera-infra"
  default     = "simphera"
}

variable "linuxNodeSize" {
  type        = list(string)
  description = "The machine size of the Linux nodes for the regular services, user must check the availability of the instance types for the region. The list is ordered by priority where the first instance type gets the highest priority. Instance types must fulfill the following requirements: 64 GB RAM, 16 vCPUs, at least 110 IPs, at least 2 availability zones."
  default     = ["m6a.4xlarge", "m5a.4xlarge", "m5.4xlarge", "m6i.4xlarge", "m4.4xlarge", "m7i.4xlarge", "m7a.4xlarge"]
}

variable "linuxNodeCountMin" {
  type        = number
  description = "The minimum number of Linux nodes for the regular services"
  default     = 1
}

variable "linuxNodeCountMax" {
  type        = number
  description = "The maximum number of Linux nodes for the regular services"
  default     = 12
}

variable "linuxNodeDiskSize" {
  type        = number
  description = "The disk size in GiB of the nodes for the regular services"
  default     = 200
}

variable "linuxExecutionNodeSize" {
  type        = list(string)
  description = "The machine size of the Linux nodes for the job execution, user must check the availability of the instance types for the region. The list is ordered by priority where the first instance type gets the highest priority. Instance types must fulfill the following requirements: 64 GB RAM, 16 vCPUs, at least 110 IPs, at least 2 availability zones."
  default     = ["m6a.4xlarge", "m5a.4xlarge", "m5.4xlarge", "m6i.4xlarge", "m4.4xlarge", "m7i.4xlarge", "m7a.4xlarge"]
}

variable "linuxExecutionNodeCapacityType" {
  type        = string
  description = "The capacity type of the Linux nodes to be used. Defaults to 'ON_DEMAND' and can be changed to 'SPOT'. Be ware that using spot instances can result in abrupt termination of simulation/validation jobs and corresponding 'error' results."
  default     = "ON_DEMAND"
}

variable "linuxExecutionNodeCountMin" {
  type        = number
  description = "The minimum number of Linux nodes for the job execution"
  default     = 0
}

variable "linuxExecutionNodeCountMax" {
  type        = number
  description = "The maximum number of Linux nodes for the job execution"
  default     = 10
}

variable "linuxExecutionNodeDiskSize" {
  type        = number
  description = "The disk size in GiB of the nodes for the job execution"
  default     = 200
}

variable "additionalNodePools" {
  type = list(object({
    node_group_name   = string
    instance_types    = list(string)
    capacity_type     = optional(string, "ON_DEMAND")
    max_size          = number
    min_size          = number
    custom_ami_id     = optional(string, "")
    ami_type          = optional(string, "AL2023_x86_64_STANDARD")
    block_device_name = optional(string, "/dev/xvdb")
    volume_size       = number
    k8s_labels        = optional(map(string), {})
    k8s_taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
  }))
  description = "Additional EKS managed node pools. All additional node pools use the cluster private subnets."
  default     = []

  validation {
    condition     = length(distinct([for node_pool in var.additionalNodePools : node_pool.node_group_name])) == length(var.additionalNodePools)
    error_message = "Each additional node pool must have a unique node_group_name."
  }

  validation {
    condition = alltrue([
      for node_pool in var.additionalNodePools :
      can(regex("^[0-9A-Za-z][0-9A-Za-z_-]*$", node_pool.node_group_name)) &&
      !contains(["default", "execnodes", "gpuivsnodes", "winexecnodes"], node_pool.node_group_name) &&
      !startswith(node_pool.node_group_name, "gpuexecnodes-")
    ])
    error_message = "Additional node pool names must use letters, numbers, underscores, or hyphens and must not conflict with built-in node pool names."
  }

  validation {
    condition = alltrue([
      for node_pool in var.additionalNodePools :
      length(node_pool.instance_types) > 0 &&
      node_pool.min_size >= 0 &&
      node_pool.max_size >= node_pool.min_size &&
      node_pool.volume_size > 0
    ])
    error_message = "Each additional node pool must provide at least one instance type, non-negative min_size, max_size greater than or equal to min_size, and a positive volume_size."
  }

  validation {
    condition     = alltrue([for node_pool in var.additionalNodePools : contains(["ON_DEMAND", "SPOT"], node_pool.capacity_type)])
    error_message = "Each additional node pool capacity_type must be either ON_DEMAND or SPOT."
  }

  validation {
    condition = alltrue(flatten([
      for node_pool in var.additionalNodePools : [
        for taint in node_pool.k8s_taints :
        contains(["NO_EXECUTE", "NO_SCHEDULE", "PREFER_NO_SCHEDULE"], taint.effect)
      ]
    ]))
    error_message = "Each additional node pool taint effect must be NO_EXECUTE, NO_SCHEDULE, or PREFER_NO_SCHEDULE."
  }
}

variable "gpuNodePool" {
  type        = bool
  description = "Specifies whether an additional node pool for gpu job execution is added to the kubernetes cluster"
  default     = false
}

variable "gpuNodeCountMin" {
  type        = number
  description = "The minimum number of nodes for gpu job execution"
  default     = 0
}

variable "gpuNodeCountMax" {
  type        = number
  description = "The maximum number of nodes for gpu job execution"
  default     = 12
}

variable "gpuNodeSize" {
  type        = list(string)
  description = "The machine size of the nodes for the gpu job execution"
  default     = ["g5.2xlarge"]
}

variable "gpuNodeDiskSize" {
  type        = number
  description = "The disk size in GiB of the nodes for the gpu job execution"
  default     = 100
}

variable "ivsGpuNodePool" {
  type        = bool
  description = "Specifies whether an additional node pool for IVS gpu job execution is added to the kubernetes cluster"
  default     = false
}

variable "ivsGpuDriverVersion" {
  type        = string
  description = "Specifies driver version for IVS gpu nodes"
  default     = "550.90.07"
}

variable "ivsGpuNodeSize" {
  type        = list(string)
  description = "The machine size of the GPU nodes for IVS jobs"
  default     = ["g4dn.2xlarge"]
}

variable "ivsGpuNodeCountMin" {
  type        = number
  description = "The minimum number of GPU nodes nodes for IVS jobs"
  default     = 0
}

variable "ivsGpuNodeCountMax" {
  type        = number
  description = "The maximum number of GPU nodes nodes for IVS jobs"
  default     = 2
}

variable "ivsGpuNodeDiskSize" {
  type        = number
  description = "The disk size in GiB of the nodes for the IVS gpu job execution"
  default     = 100
}

variable "licenseServer" {
  type        = bool
  description = "Specifies whether a license server VM will be created."
  default     = false
}

variable "codemeter" {
  type        = string
  description = "Download link for codemeter rpm package."
  default     = "https://www.wibu.com/support/user/user-software/file/download/15803.html?tx_wibudownloads_downloadlist%5BdirectDownload%5D=directDownload&tx_wibudownloads_downloadlist%5BuseAwsS3%5D=0&cHash=8dba7ab094dec6267346f04fce2a2bcd"
}

variable "kubernetesVersion" {
  type        = string
  description = "The kubernetes version of the EKS cluster."
  default     = "1.36"
}

variable "vpcId" {
  type        = string
  description = "The ID of preconfigured VPC. Change from 'null' to use already existing VPC."
  default     = null
}

variable "vpcCidr" {
  type        = string
  description = "The CIDR for the virtual private cluster."
  default     = "10.1.0.0/18"
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "List of IDs for the private subnets."
  default     = []
  validation {
    condition     = alltrue([for id in var.private_subnet_ids : can(regex("^subnet-[0-9a-fA-F]{8,17}$", id))])
    error_message = "Each subnet ID must start with 'subnet-' followed by 8 to 17 hexadecimal characters."
  }
}

variable "vpcPrivateSubnets" {
  type        = list(string)
  description = "List of CIDRs for the private subnets."
  default     = ["10.1.0.0/22", "10.1.4.0/22", "10.1.8.0/22"]
  validation {
    condition = alltrue([
    for cidr in var.vpcPrivateSubnets : can(regex("^((25[0-5]|2[0-4]\\d|1\\d{2}|[1-9]?\\d)\\.){3}(25[0-5]|2[0-4]\\d|1\\d{2}|[1-9]?\\d)/(3[0-2]|[12]?\\d)$", cidr) != null)])
    error_message = "Each subnet CIDR must be a valid IPv4 CIDR block like '10.0.0.0/24'."
  }
}

variable "public_subnet_ids" {
  type        = list(string)
  description = "List of IDs for the public subnets."
  default     = []
  validation {
    condition     = alltrue([for id in var.public_subnet_ids : can(regex("^subnet-[0-9a-fA-F]{8,17}$", id))])
    error_message = "Each subnet ID must start with 'subnet-' followed by 8 to 17 hexadecimal characters."
  }
}

variable "vpcPublicSubnets" {
  type        = list(string)
  description = "List of CIDRs for the public subnets."
  default     = ["10.1.12.0/22", "10.1.16.0/22", "10.1.20.0/22"]
  validation {
    condition = alltrue([
    for cidr in var.vpcPublicSubnets : can(regex("^((25[0-5]|2[0-4]\\d|1\\d{2}|[1-9]?\\d)\\.){3}(25[0-5]|2[0-4]\\d|1\\d{2}|[1-9]?\\d)/(3[0-2]|[12]?\\d)$", cidr) != null)])
    error_message = "Each subnet CIDR must be a valid IPv4 CIDR block like '10.0.0.0/24'."
  }
}

variable "eks_api_subnet_ids" {
  type        = list(string)
  description = "List of IDs for the EKS API subnets"
  default     = []
  validation {
    condition     = alltrue([for id in var.eks_api_subnet_ids : can(regex("^subnet-[0-9a-fA-F]{8,17}$", id))])
    error_message = "Each subnet ID must start with 'subnet-' followed by 8 to 17 hexadecimal characters."
  }
}

variable "ecr_pullthrough_cache_rule_config" {
  type = object({
    enable = bool
    exist  = bool
  })

  description = "Specifies if ECR pull through cache rule and accompanying resources will be created. Key 'enable' indicates whether pull through cache rule needs to be enabled for the cluster. When 'enable' is set to 'true', key 'exist' indicates whether pull through cache rule already exists for region's private ECR. If key 'enable' is set to 'true', IAM policy will be attached to the cluster's nodes. Additionally, if 'exist' is set to 'false', credentials for upstream registry and pull through cache rule will be created"
  default = {
    enable = false
    exist  = false
  }
}

variable "rtMaps_link" {
  type        = string
  description = "Download link for RTMaps license server."
  default     = "http://dl.intempora.com/RTMaps4/rtmaps_4.9.0_ubuntu1804_x86_64_release.tar.bz2"
}

variable "map_accounts" {
  type        = list(string)
  description = "Additional AWS account numbers to add to the aws-auth ConfigMap"
  default     = []
}

variable "map_roles" {
  type = list(object({
    rolearn  = string
    username = string
    groups   = list(string)
  }))
  description = "Additional IAM roles to add to the aws-auth ConfigMap"
  default     = []
}

variable "map_users" {
  type = list(object({
    userarn  = string
    username = string
    groups   = list(string)
  }))
  description = "Additional IAM users to add to the aws-auth ConfigMap"
  default     = []
}

variable "ingress_nginx_config" {
  type = object({
    enable          = bool
    helm_repository = optional(string, "https://kubernetes.github.io/ingress-nginx")
    helm_version    = optional(string, "4.12.1")
    chart_values = optional(string, <<-YAML
controller:
  images:
    registry: "registry.k8s.io"
  service:
    annotations:
      service.beta.kubernetes.io/aws-load-balancer-scheme: internet-facing
  allowSnippetAnnotations: true
  config:
    strict-validate-path-type: false
    annotations-risk-level: Critical
YAML
    )
  })
  description = "Input configuration for ingress-nginx service deployed with helm release. By setting key 'enable' to 'true', ingress-nginx service will be deployed. 'helm_repository' is an URL for the repository of ingress-nginx helm chart, where 'helm_version' is its respective version of a chart. 'chart_values' is used for changing default values.yaml of an ingress-nginx chart."
  default = {
    enable = false
  }
}

variable "traefik_config" {
  type = object({
    enable          = bool
    chain_mode      = optional(bool, false)
    helm_repository = optional(string, "https://helm.traefik.io/traefik")
    helm_version    = optional(string, "40.2.0")
    chart_values    = optional(string, "")
  })
  description = "Input configuration for Traefik ingress controller. Deployed in front of ingress-nginx when using chaining mode."
  default = {
    enable = false
  }
}

variable "simpheraInstances" {
  type = map(object({
    name                         = string
    postgresqlApplyImmediately   = bool
    postgresqlVersion            = string
    postgresqlStorage            = number
    postgresqlMaxStorage         = number
    db_instance_type_simphera    = string
    enable_keycloak              = bool
    postgresqlStorageKeycloak    = number
    postgresqlMaxStorageKeycloak = number
    db_instance_type_keycloak    = string
    k8s_namespace                = string
    secretname                   = string
    simphera_url                 = optional(string)
    enable_backup_service        = bool
    backup_retention             = number
    enable_deletion_protection   = bool
    enable_minio                 = bool
    enable_s3_mount              = optional(bool, false)
    s3_cors_rules = optional(list(object({
      id              = string
      allowed_methods = list(string)
      allowed_origins = list(string)
      allowed_headers = optional(list(string), [])
      expose_headers  = optional(list(string), [])
      max_age_seconds = optional(number)
    })), [])
    s3_lifecycle_rules = list(object({
      id              = string
      path            = string
      expiration_days = number
    }))
  }))
  description = "A list containing the individual SIMPHERA instances, such as 'staging' and 'production'."
  validation {
    condition = (
      var.s3_csi_config.enable ||
      alltrue([for instance in var.simpheraInstances : !instance.enable_s3_mount])
    )
    error_message = "enable_s3_mount requires s3_csi_config.enable to be true."
  }
  default = {
    "production" = {
      name                         = "production"
      postgresqlApplyImmediately   = false
      postgresqlVersion            = "16"
      postgresqlStorage            = 20
      postgresqlMaxStorage         = 100
      enable_keycloak              = true
      postgresqlStorageKeycloak    = 20
      postgresqlMaxStorageKeycloak = 100
      db_instance_type_keycloak    = "db.t4g.large"
      db_instance_type_simphera    = "db.t4g.large"
      k8s_namespace                = "simphera"
      secretname                   = "aws-simphera-dev-production"
      simphera_url                 = null
      enable_backup_service        = true
      backup_retention             = 35
      enable_deletion_protection   = true
      enable_minio                 = true
      enable_s3_mount              = false
      s3_lifecycle_rules           = null
      s3_cors_rules                = null
    }
  }
}

variable "ivsInstances" {
  type = map(object({
    backup_retention      = optional(number, 7)
    backup_schedule       = optional(string, "cron(0 1 * * ? *)")
    backup_service_enable = optional(bool, false)
    data_bucket = object({
      name   = string
      create = optional(bool, true)
    })
    db_instance_type_ivs                 = optional(string, "db.t4g.small")
    enable_deletion_protection           = optional(bool, true)
    enable_ivs_authentication            = optional(bool, true)
    goofys_user_agent_sdk_and_go_version = optional(map(string), { sdk_version = "1.44.37", go_version = "1.17.7" })
    ivs_release_name                     = optional(string, "ivs")
    k8s_namespace                        = string
    opensearch = optional(object({
      enable                  = optional(bool, false)
      engine_version          = optional(string, "OpenSearch_2.17")
      instance_count          = optional(number, 1)
      instance_type           = optional(string, "m7g.medium.search")
      master_user_secret_name = optional(string, null)
      volume_size             = optional(number, 100)
      }),
      {}
    )
    postgresqlApplyImmediately = optional(bool, false)
    postgresqlVersion          = optional(string, "16")
    raw_data_bucket = object({
      name   = string
      create = optional(bool, true)
    })
    database_secretname = optional(string, "aws-ivs-auth")
  }))
  description = "A list containing the individual IVS instances, such as 'staging' and 'production'. 'opensearch' object is used for enabling AWS OpenSearch Domain creation.'opensearch.master_user_secret_name' is an AWS secret containing key 'master_user' and 'master_password'. 'opensearch.instance_type' must have option for ebs storage, check available type at https://aws.amazon.com/opensearch-service/pricing/"
  default = {
    "production" = {
      data_bucket = {
        name = "demo-ivs"
      }
      k8s_namespace = "ivs"
      opensearch = {
        enable = false
      }
      raw_data_bucket = {
        name = "demo-ivs-rawdata"
      }
    }
  }
}

variable "enable_patching" {
  type        = bool
  description = "Scans license server EC2 instance and EKS nodes for updates. Installs patches on license server automatically. EKS nodes need to be updated manually."
  default     = false
}

variable "scan_schedule" {
  type        = string
  description = "6-field Cron expression describing the scan maintenance schedule. Must not overlap with variable install_schedule."
  default     = "cron(0 0 * * ? *)"
}

variable "install_schedule" {
  type        = string
  description = "6-field Cron expression describing the install maintenance schedule. Must not overlap with variable scan_schedule."
  default     = "cron(0 3 * * ? *)"
}

variable "maintainance_duration" {
  type        = number
  description = "How long in hours for the maintenance window."
  default     = 3
}

variable "cloudwatch_retention" {
  type        = number
  description = "Global cloudwatch retention period for the EKS, VPC, SSM, and PostgreSQL logs."
  default     = 7
}

variable "node_monitoring_config" {
  type = object({
    enable                 = optional(bool, false)
    notification_emails    = optional(list(string), [])
    monitored_node_groups  = optional(list(string), [])
    node_count_threshold   = optional(number, 3)
    node_uptime_hours      = optional(number, 3)
    check_interval_minutes = optional(number, 15)
  })
  description = "Configures email alerts for selected EKS node groups. monitored_node_groups contains logical node group names without AWS-generated suffixes."
  default     = {}

  validation {
    condition     = !var.node_monitoring_config.enable || length(var.node_monitoring_config.notification_emails) > 0
    error_message = "At least one notification email must be provided when EKS node monitoring is enabled."
  }

  validation {
    condition = alltrue([
      for email in var.node_monitoring_config.notification_emails :
      can(regex("^[^[:space:]@]+@[^[:space:]@]+\\.[^[:space:]@]+$", email))
    ])
    error_message = "Each node monitoring notification email must be a valid email address."
  }

  validation {
    condition = (
      !var.node_monitoring_config.enable ||
      length(var.node_monitoring_config.monitored_node_groups) > 0
    )
    error_message = "At least one logical node group name must be provided when EKS node monitoring is enabled."
  }

  validation {
    condition = (
      length(distinct(var.node_monitoring_config.monitored_node_groups)) ==
      length(var.node_monitoring_config.monitored_node_groups)
    )
    error_message = "Each monitored node group name must be unique."
  }

  validation {
    condition = (
      var.node_monitoring_config.node_count_threshold >= 0 &&
      floor(var.node_monitoring_config.node_count_threshold) == var.node_monitoring_config.node_count_threshold &&
      var.node_monitoring_config.node_uptime_hours > 0 &&
      var.node_monitoring_config.check_interval_minutes >= 1 &&
      floor(var.node_monitoring_config.check_interval_minutes) == var.node_monitoring_config.check_interval_minutes
    )
    error_message = "Node count threshold must be a non-negative integer, node uptime must be positive, and check interval must be a positive whole number of minutes."
  }
}

variable "cloudwatch_observability_config" {
  type = object({
    enable           = bool
    retention_period = number
  })
  description = "Input configuration for AWS EKS add-on amazon-cloudwatch-observability. By setting key 'enable' to 'true', amazon-cloudwatch-observability add-on is deployed."
  default = {
    enable           = false
    retention_period = 30
  }
}

variable "cluster_autoscaler_config" {
  type = object({
    enable          = optional(bool, true)
    helm_repository = optional(string, "https://kubernetes.github.io/autoscaler")
    helm_version    = optional(string, "9.52.1")
    chart_values = optional(string, <<-YAML

    YAML
    )
  })
  description = "Input configuration for cluster-autoscaler deployed with helm release. By setting key 'enable' to 'true', cluster-autoscaler release will be deployed. 'helm_repository' is an URL for the repository of cluster-autoscaler helm chart, where 'helm_version' is its respective version of a chart. 'chart_values' is used for changing default values.yaml of a cluster-autoscaler chart."
  default     = {}
}

variable "coredns_config" {
  type = object({
    enable               = optional(bool, true)
    configuration_values = optional(string, null)
  })
  description = "Input configuration for AWS EKS add-on coredns. By setting key 'enable' to 'true', coredns add-on is deployed. Key 'configuration_values' is used to change add-on configuration. Its content should follow add-on configuration schema (see https://aws.amazon.com/blogs/containers/amazon-eks-add-ons-advanced-configuration/)."
  default = {
    enable = true
  }
}

variable "efs_csi_config" {
  type = object({
    enable = optional(bool, true)
  })
  description = "Input configuration for AWS EKS add-on efs csi. By setting key 'enable' to 'true', efs csi add-on is deployed."
  default = {
    enable = true
  }
}

variable "s3_csi_config" {
  type = object({
    enable = optional(bool, false)
    configuration_values = optional(string, <<-YAML
node:
    tolerateAllTaints: true
YAML
    )
  })
  description = "Input configuration for AWS EKS add-on aws-mountpoint-s3-csi-driver. By setting key 'enable' to 'true', aws-mountpoint-s3-csi-driver add-on is deployed. Key 'configuration_values' is used to change add-on configuration. Its content should follow add-on configuration schema (see https://aws.amazon.com/blogs/containers/amazon-eks-add-ons-advanced-configuration/)."
  default = {
    enable = false
  }
}

variable "aws_load_balancer_controller_config" {
  type = object({
    enable          = optional(bool, false)
    helm_repository = optional(string, "https://aws.github.io/eks-charts")
    helm_version    = optional(string, "1.4.5")
    chart_values = optional(string, <<-YAML

    YAML
    )
  })
  description = "Input configuration for load_balancer_controller deployed with helm release. By setting key 'enable' to 'true', load_balancer_controller release will be deployed. 'helm_repository' is an URL for the repository of load_balancer_controller helm chart, where 'helm_version' is its respective version of a chart. 'chart_values' is used for changing default values.yaml of a load_balancer_controller chart."
  default = {
    enable = false
  }
}

variable "gpu_operator_config" {
  type = object({
    enable          = optional(bool, true)
    helm_repository = optional(string, "https://helm.ngc.nvidia.com/nvidia")
    helm_version    = optional(string, "v26.3.2")
    driver_versions = optional(list(string), ["595.71.05"])
    chart_values = optional(string, <<-YAML

    YAML
    )
  })
  description = "Input configuration for the GPU operator chart deployed with helm release. By setting key 'enable' to 'true', GPU operator will be deployed. 'helm_repository' is an URL for the repository of the GPU operator helm chart, where 'helm_version' is its respective version of a chart. 'chart_values' is used for changing default values.yaml of the GPU operator chart."
  default = {
    enable = false
  }
}

variable "windows_execution_node" {
  type = object({
    enable         = bool
    node_size      = list(string)
    capacity_type  = string
    disk_size      = number
    node_count_min = number
    node_count_max = number
  })
  description = "Configuration for Windows node group. 'node_size' stands for the machine size of the nodes for the job execution, user must check the availability of the instance types for the region. The list is ordered by priority where the first instance type gets the highest priority. 'disk_size' stands for the disk size in GiB of the nodes for the job execution. 'node_count_min' stands for the minimum number of the nodes for the job execution. 'node_count_max' stand for the maximum number of the nodes for the job execution"
  default = {
    enable         = false
    node_size      = ["m6a.4xlarge", "m5a.4xlarge", "m5.4xlarge", "m6i.4xlarge", "m4.4xlarge", "m7i.4xlarge", "m7a.4xlarge"]
    capacity_type  = "ON_DEMAND"
    disk_size      = 200
    node_count_min = 0
    node_count_max = 2
  }
}

variable "linuxNodeAmiType" {
  type        = string
  description = "Specifies the AMI type to use for the linux execution and default nodes. Can be 'BOTTLEROCKET_x86_64' or 'AL2023_x86_64_STANDARD'"
  default     = "AL2023_x86_64_STANDARD"
  validation {
    condition     = contains(["AL2023_x86_64_STANDARD", "BOTTLEROCKET_x86_64"], var.linuxNodeAmiType)
    error_message = "AMI type must be either AL2023_x86_64_STANDARD or BOTTLEROCKET_x86_64"
  }
}

variable "aws_managed_kms" {
  type        = bool
  description = "Flag for using AWS managed KMS keys instead of customer managed KMS keys for EKS resources, cloudwatch log groups and S3 bucket logs."
  default     = false
}

variable "vpc_cni_addon_configuration" {
  description = "A YAML string of the configuration values to be applied to the AWS VPC CNI addon. For a list of valid configuration values run `aws eks describe-addon-configuration` for the vpc-cni, as described here: https://docs.aws.amazon.com/cli/latest/reference/eks/describe-addon-versions.html)"
  type        = string
  default     = <<-YAML
    enableNetworkPolicy: "true"
    YAML
}
