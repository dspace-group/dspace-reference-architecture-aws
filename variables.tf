variable "infrastructure_name" {
  description = "Name of the infrastructure, used as prefix of AWS and Kubernetes resource names. Lowercase letters, digits and single hyphens, starting with a letter, 1 to 27 characters."
  type        = string
  default     = "simphera-infra"
  validation {
    condition     = can(regex("^[a-z](-?[a-z0-9])*$", var.infrastructure_name))
    error_message = "infrastructure_name must consist of lowercase letters, digits and single hyphens, start with a letter and not end with a hyphen."
  }
  validation {
    condition     = length(var.infrastructure_name) <= 27
    error_message = "infrastructure_name must not be longer than 27 characters, otherwise derived IAM role names exceed the limit of 64 characters."
  }
}

variable "database" {
  description = <<-EOT
    Configuration of the PostgreSQL RDS instance used by SIMPHERA.
      db_name: Name of the database created in the instance; letters, digits and underscores, starting with a letter, at most 63 characters.
      postgresqlApplyImmediately: Apply modifications immediately instead of in the next maintenance window.
      postgresqlStorage: Initial allocated storage in GiB.
      postgresqlMaxStorage: Upper limit in GiB for storage autoscaling.
      postgresqlVersion: PostgreSQL major version.
      db_instance_type: RDS instance class, e.g. db.t4g.large.
      enable_deletion_protection: Protect the instance against deletion.
      multi_az: Deploy a standby instance in a second availability zone.
      secret_name: Name of the Secrets Manager secret holding the database credentials.
      cloudwatch_retention: (optional) Retention in days of the database CloudWatch logs; defaults to the global cloudwatch_retention.
      backup.enable: (optional) Back up the instance with AWS Backup; defaults to false.
      backup.retention_days: (optional) Retention in days of the AWS Backup recovery points; defaults to 35.
      backup.schedule: (optional) AWS Backup schedule as cron expression in UTC; defaults to daily at 03:00.
      backup.start_window_minutes: (optional) Minutes after the scheduled time within which the AWS Backup job must start; defaults to 60.
      backup.native_retention_days: (optional) Retention in days of the native RDS automated backups, 0 disables them; defaults to 1.
      backup.native_window: (optional) Daily UTC window for native RDS automated backups, e.g. 01:00-02:00; must not overlap with backup.schedule. Chosen by AWS if unset.
  EOT
  type = object({
    db_name                    = string
    postgresqlApplyImmediately = bool
    postgresqlStorage          = number
    postgresqlMaxStorage       = number
    postgresqlVersion          = string
    db_instance_type           = string
    enable_deletion_protection = bool
    multi_az                   = bool
    secret_name                = string
    cloudwatch_retention       = optional(number)
    backup = optional(object({
      enable                = optional(bool, false)
      retention_days        = optional(number, 35)
      schedule              = optional(string, "cron(0 3 * * ? *)")
      start_window_minutes  = optional(number, 60)
      native_retention_days = optional(number, 1)
      native_window         = optional(string)
    }), {})
  })
  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,62}$", var.database.db_name))
    error_message = "database.db_name must start with a letter, contain only letters, digits and underscores and be at most 63 characters long."
  }
  default = {
    db_name                    = "simphera"
    postgresqlApplyImmediately = true
    postgresqlStorage          = 20
    postgresqlMaxStorage       = 100
    postgresqlVersion          = "15"
    db_instance_type           = "db.t4g.large"
    enable_deletion_protection = false
    multi_az                   = false
    secret_name                = "simphera-db-secret"
  }
}

variable "data_management" {
  description = <<-EOT
    Configuration of the SIMPHERA data management components (S3 buckets, OpenSearch).
      enable: (optional) Deploy data management; defaults to true.
      buckets[].create: Create the bucket.
      buckets[].name: Name of the bucket; must follow the S3 bucket naming rules (3 to 63 lowercase letters, digits, hyphens and dots) and be unique in the list. With backup enabled, <infrastructure_name>-backup-s3-<name> must not exceed 50 characters.
      buckets[].versioning: Enable object versioning.
      buckets[].logging: Enable server access logging to the logging bucket.
      buckets[].noncurrent_version_expiration_days: (optional) Days after which noncurrent object versions expire; requires versioning. Defaults to buckets[].backup.retention_days if backup is enabled, otherwise versions are kept.
      buckets[].backup.enable: (optional) Back up the bucket with AWS Backup, requires versioning; defaults to false.
      buckets[].backup.retention_days: (optional) Retention in days of the AWS Backup recovery points; defaults to 35.
      buckets[].backup.schedule: (optional) AWS Backup schedule as cron expression in UTC; defaults to daily at 03:00.
      buckets[].backup.start_window_minutes: (optional) Minutes after the scheduled time within which the AWS Backup job must start; defaults to 60.
      opensearch.enable: Deploy an OpenSearch domain.
      opensearch.domain_name: Name of the OpenSearch domain; 3 to 28 lowercase letters, digits and hyphens, starting with a letter.
      opensearch.engine_version: OpenSearch engine version, e.g. OpenSearch_2.17.
      opensearch.instance_type: Instance type of the data nodes.
      opensearch.instance_count: Number of data nodes.
      opensearch.volume_size: EBS volume size in GiB per data node.
      opensearch.master_user_secret_name: Name of the Secrets Manager secret holding the master user credentials.
      k8s_namespace: Kubernetes namespace for the data management components; DNS-1123 label of at most 63 characters that must not start with kube- or be default, nginx, traefik-ingress or amazon-cloudwatch.
      pvc_backup.enable: (optional) Back up the EBS volumes of PVCs using the storage class gp3-backup with AWS Backup; defaults to false.
      pvc_backup.retention_days: (optional) Retention in days of the AWS Backup recovery points; defaults to 35.
      pvc_backup.schedule: (optional) AWS Backup schedule as cron expression in UTC; defaults to daily at 03:00.
      pvc_backup.start_window_minutes: (optional) Minutes after the scheduled time within which the AWS Backup job must start; defaults to 60.
  EOT
  type = object({
    enable = optional(bool, true)
    buckets = list(object({
      create                             = bool
      name                               = string
      versioning                         = bool
      logging                            = bool
      noncurrent_version_expiration_days = optional(number)
      backup = optional(object({
        enable               = optional(bool, false)
        retention_days       = optional(number, 35)
        schedule             = optional(string, "cron(0 3 * * ? *)")
        start_window_minutes = optional(number, 60)
      }), {})
    }))
    opensearch = object({
      enable                  = bool
      domain_name             = string
      engine_version          = string
      instance_type           = string
      instance_count          = number
      volume_size             = number
      master_user_secret_name = string
    })
    k8s_namespace = string
    pvc_backup = optional(object({
      enable               = optional(bool, false)
      retention_days       = optional(number, 35)
      schedule             = optional(string, "cron(0 3 * * ? *)")
      start_window_minutes = optional(number, 60)
    }), {})
  })
  validation {
    condition     = alltrue([for b in var.data_management.buckets : !b.backup.enable || (b.create && b.versioning)])
    error_message = "Buckets with backup enabled must be created and have versioning enabled."
  }
  validation {
    condition     = alltrue([for b in var.data_management.buckets : b.noncurrent_version_expiration_days == null || b.versioning])
    error_message = "noncurrent_version_expiration_days requires versioning to be enabled on the bucket."
  }
  validation {
    condition = alltrue([
      for b in var.data_management.buckets :
      can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", b.name)) && !strcontains(b.name, "..") && !can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", b.name))
    ])
    error_message = "Bucket names must be 3 to 63 characters of lowercase letters, digits, hyphens and dots, start and end with a letter or digit, contain no consecutive dots and not be formatted as an IP address."
  }
  validation {
    condition = alltrue([
      for b in var.data_management.buckets :
      !anytrue([for p in ["xn--", "sthree-", "amzn-s3-demo-"] : startswith(b.name, p)]) &&
      !anytrue([for s in ["-s3alias", "--ol-s3", ".mrap", "--x-s3", "--table-s3"] : endswith(b.name, s)])
    ])
    error_message = "Bucket names must not start with xn--, sthree- or amzn-s3-demo- and must not end with -s3alias, --ol-s3, .mrap, --x-s3 or --table-s3."
  }
  validation {
    condition     = length(distinct([for b in var.data_management.buckets : b.name])) == length(var.data_management.buckets)
    error_message = "Bucket names must be unique."
  }
  validation {
    condition     = length(setintersection(toset([for b in var.data_management.buckets : b.name]), toset(["${var.infrastructure_name}-logs", "${var.infrastructure_name}-license-server-bucket"]))) == 0
    error_message = "Bucket names must differ from the buckets created by this configuration: <infrastructure_name>-logs and <infrastructure_name>-license-server-bucket."
  }
  validation {
    condition     = alltrue([for b in var.data_management.buckets : !b.backup.enable || length("${var.infrastructure_name}-backup-s3-${b.name}") <= 50])
    error_message = "With backup enabled, <infrastructure_name>-backup-s3-<bucket name> must not exceed 50 characters (AWS Backup plan name limit). Use a shorter bucket or infrastructure name."
  }
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,27}$", var.data_management.opensearch.domain_name))
    error_message = "opensearch.domain_name must be 3 to 28 characters of lowercase letters, digits and hyphens and start with a letter."
  }
  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", var.data_management.k8s_namespace))
    error_message = "k8s_namespace must be a DNS-1123 label: at most 63 lowercase letters, digits or hyphens, starting and ending with a letter or digit."
  }
  validation {
    condition     = !startswith(var.data_management.k8s_namespace, "kube-") && !contains(["default", "nginx", "traefik-ingress", "amazon-cloudwatch"], var.data_management.k8s_namespace)
    error_message = "k8s_namespace must not start with kube- and must not be default, nginx, traefik-ingress or amazon-cloudwatch, which are reserved or created by other components."
  }
  default = {
    enable = true
    buckets = [
      {
        create     = true
        name       = "raw-data-storage"
        versioning = false
        logging    = false
      },
      {
        create     = true
        name       = "data-storage"
        versioning = false
        logging    = false
      }
    ]
    opensearch = {
      enable                  = false
      domain_name             = "data-management-domain"
      engine_version          = "OpenSearch_2.17"
      instance_type           = "m7g.medium.search"
      instance_count          = 1
      volume_size             = 100
      master_user_secret_name = "opensearch-master-user"
    }
    k8s_namespace = "datamanagement"
  }
}

variable "vpc" {
  description = <<-EOT
    VPC configuration. Set id and the subnet ids to use an existing VPC, otherwise a new VPC is created.
      id: (optional) Id of an existing VPC.
      cidr_block: CIDR block of the VPC.
      private_subnets_cidrs: CIDR blocks of the private subnets, one per availability zone.
      public_subnets_cidrs: CIDR blocks of the public subnets, one per availability zone.
      private_subnets_ids: (optional) Ids of existing private subnets.
      public_subnets_ids: (optional) Ids of existing public subnets.
      flow_logs_retention: (optional) Retention in days of the VPC flow logs.
  EOT
  type = object({
    id                    = optional(string)
    cidr_block            = string
    private_subnets_cidrs = list(string)
    public_subnets_cidrs  = list(string)
    private_subnets_ids   = optional(list(string))
    public_subnets_ids    = optional(list(string))
    flow_logs_retention   = optional(number)
  })
  default = {
    cidr_block            = "10.1.0.0/18"
    private_subnets_cidrs = ["10.1.0.0/22", "10.1.4.0/22", "10.1.8.0/22"]
    public_subnets_cidrs  = ["10.1.12.0/22", "10.1.16.0/22", "10.1.20.0/22"]
  }
}

variable "eks" {
  description = <<-EOT
    Configuration of the EKS cluster and its managed node groups.
      kubernetes_version: Kubernetes version of the cluster.
      api_subnet_ids: (optional) Subnet ids for the cluster API endpoint; defaults to [].
      map_principals[].arn: ARN of the IAM principal granted cluster access.
      map_principals[].groups: Kubernetes groups assigned to the principal.
      cloudwatch_log_group_retention: (optional) Retention in days of the cluster log group.
      node_groups.<key>.node_group_name: Name of the node group; letters, digits, hyphens and underscores, starting with a letter or digit, at most 36 characters, unique across node_groups and gpu_node_groups and without "gpu" in it.
      node_groups.<key>.instance_types: Instance types, in order of preference.
      node_groups.<key>.capacity_type: (optional) ON_DEMAND or SPOT; defaults to ON_DEMAND.
      node_groups.<key>.max_size: Maximum number of nodes.
      node_groups.<key>.min_size: Minimum number of nodes.
      node_groups.<key>.custom_ami_id: (optional) Custom AMI id; defaults to "" (EKS optimized AMI).
      node_groups.<key>.ami_type: (optional) AMI type; defaults to AL2023_x86_64_STANDARD.
      node_groups.<key>.block_device_name: (optional) Device name of the data volume; defaults to /dev/xvdb.
      node_groups.<key>.volume_size: Size in GiB of the data volume.
      node_groups.<key>.k8s_labels: (optional) Kubernetes labels of the nodes; keys follow the Kubernetes qualified name syntax with at most 82 characters, values have at most 63 characters; defaults to {}.
      node_groups.<key>.k8s_taints: (optional) Kubernetes taints of the nodes; defaults to [].
      node_groups.<key>.k8s_taints[].key: Taint key; Kubernetes qualified name.
      node_groups.<key>.k8s_taints[].value: Taint value; at most 63 characters of letters, digits, hyphens, underscores and dots, may be empty.
      node_groups.<key>.k8s_taints[].effect: Taint effect: NO_SCHEDULE, PREFER_NO_SCHEDULE or NO_EXECUTE.
      enable_gpu_node_groups: (optional) Create the GPU node groups; defaults to false.
      gpu_node_groups.<key>.node_group_name: Name of the GPU node group; same rules as for node_groups, but it must contain "gpu".
      gpu_node_groups.<key>.instance_types: GPU instance types, in order of preference.
      gpu_node_groups.<key>.capacity_type: (optional) ON_DEMAND or SPOT; defaults to ON_DEMAND.
      gpu_node_groups.<key>.max_size: Maximum number of nodes.
      gpu_node_groups.<key>.min_size: Minimum number of nodes.
      gpu_node_groups.<key>.custom_ami_id: (optional) Custom AMI id; defaults to "".
      gpu_node_groups.<key>.block_device_name: (optional) Device name of the data volume; defaults to /dev/sda1.
      gpu_node_groups.<key>.volume_size: Size in GiB of the data volume.
      gpu_node_groups.<key>.driver_version: (optional) NVIDIA driver version, two or three numbers separated by dots; defaults to 595.71.05.
      gpu_node_groups.<key>.k8s_labels: (optional) Kubernetes labels of the nodes; keys follow the Kubernetes qualified name syntax with at most 82 characters, values have at most 63 characters; defaults to {}.
      gpu_node_groups.<key>.k8s_taints: (optional) Kubernetes taints of the nodes.
      gpu_node_groups.<key>.k8s_taints[].key: Taint key; Kubernetes qualified name.
      gpu_node_groups.<key>.k8s_taints[].value: Taint value; at most 63 characters of letters, digits, hyphens, underscores and dots, may be empty.
      gpu_node_groups.<key>.k8s_taints[].effect: Taint effect: NO_SCHEDULE, PREFER_NO_SCHEDULE or NO_EXECUTE.
  EOT
  type = object({
    kubernetes_version = string
    api_subnet_ids     = optional(list(string), [])
    map_principals = optional(list(object({
      arn    = string
      groups = list(string)
    })), [])
    cloudwatch_log_group_retention = optional(number)
    node_groups = map(object({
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
    enable_gpu_node_groups = optional(bool, false)
    gpu_node_groups = optional(map(object({
      node_group_name   = string
      instance_types    = list(string)
      capacity_type     = optional(string, "ON_DEMAND")
      max_size          = number
      min_size          = number
      custom_ami_id     = optional(string, "")
      block_device_name = optional(string, "/dev/sda1")
      volume_size       = number
      driver_version    = optional(string, "595.71.05")
      k8s_labels        = optional(map(string), {})
      k8s_taints = optional(list(object({
        key    = string
        value  = string
        effect = string
      })))
    })))
  })
  validation {
    condition = alltrue([
      for n in concat(
        [for g in values(var.eks.node_groups) : g.node_group_name],
        [for g in values(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}) : g.node_group_name]
      ) : can(regex("^[0-9A-Za-z][0-9A-Za-z_-]{0,35}$", n))
    ])
    error_message = "Each node_group_name must be 1 to 36 characters of letters, digits, hyphens and underscores and start with a letter or digit."
  }
  validation {
    condition = can({
      for n in concat(
        [for g in values(var.eks.node_groups) : g.node_group_name],
        [for g in values(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}) : g.node_group_name]
      ) : n => n
    })
    error_message = "node_group_name must be unique across node_groups and gpu_node_groups."
  }
  validation {
    condition     = length(setintersection(keys(var.eks.node_groups), keys(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}))) == 0
    error_message = "The keys of node_groups and gpu_node_groups must not overlap, otherwise one node group silently replaces the other."
  }
  validation {
    condition = (
      alltrue([for g in values(var.eks.node_groups) : !strcontains(g.node_group_name, "gpu")]) &&
      alltrue([for g in values(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}) : strcontains(g.node_group_name, "gpu")])
    )
    error_message = "The node group module selects the GPU user data by the string gpu in node_group_name: names in gpu_node_groups must contain gpu, names in node_groups must not."
  }
  validation {
    condition = alltrue(flatten([
      for m in concat(
        [for g in values(var.eks.node_groups) : g.k8s_labels],
        [for g in values(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}) : g.k8s_labels]
        ) : [
        for k, v in m :
        can(regex("^([a-z0-9]([-a-z0-9]*[a-z0-9])?(\\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*/)?[A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?$", k)) && length(k) <= 82 && can(regex("^([A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?)?$", v))
      ]
    ]))
    error_message = "k8s_labels keys must be Kubernetes qualified names (optional DNS prefix and slash, then a name of at most 63 characters) with at most 82 characters in total, values must be empty or at most 63 characters of letters, digits, hyphens, underscores and dots starting and ending with a letter or digit."
  }
  validation {
    condition = alltrue(flatten([
      for t in concat(
        flatten([for g in values(var.eks.node_groups) : g.k8s_taints]),
        flatten([for g in values(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}) : g.k8s_taints == null ? [] : g.k8s_taints])
        ) : [
        can(regex("^([a-z0-9]([-a-z0-9]*[a-z0-9])?(\\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*/)?[A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?$", t.key)) && length(t.key) <= 253 && can(regex("^([A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?)?$", t.value))
      ]
    ]))
    error_message = "k8s_taints keys must be Kubernetes qualified names (optional DNS prefix and slash, then a name of at most 63 characters), values must be empty or at most 63 characters of letters, digits, hyphens, underscores and dots starting and ending with a letter or digit."
  }
  validation {
    condition     = alltrue([for g in values(var.eks.enable_gpu_node_groups && var.eks.gpu_node_groups != null ? var.eks.gpu_node_groups : {}) : can(regex("^[0-9]+(\\.[0-9]+){1,2}$", g.driver_version))])
    error_message = "driver_version must be two or three numbers separated by dots, e.g. 595.71.05, because it is used as Kubernetes label value and in the name of the NVIDIADriver resource."
  }
  default = {
    kubernetes_version = "1.35"
    node_groups = {
      default = {
        node_group_name   = "default"
        instance_types    = ["m6a.4xlarge", "m5a.4xlarge", "m5.4xlarge", "m6i.4xlarge", "m4.4xlarge", "m7i.4xlarge", "m7a.4xlarge"]
        capacity_type     = "ON_DEMAND"
        max_size          = 3
        min_size          = 1
        ami_type          = "AL2023_x86_64_STANDARD"
        block_device_name = "/dev/xvdb"
        volume_size       = 200
        k8s_labels = {
          "product" = "data_management"
        }
      },
      execnodes = {
        node_group_name   = "execnodes"
        instance_types    = ["m6a.4xlarge", "m5a.4xlarge", "m5.4xlarge", "m6i.4xlarge", "m4.4xlarge", "m7i.4xlarge", "m7a.4xlarge"]
        capacity_type     = "ON_DEMAND"
        max_size          = 3
        min_size          = 1
        ami_type          = "AL2023_x86_64_STANDARD"
        block_device_name = "/dev/xvdb"
        volume_size       = 200
        k8s_labels = {
          "purpose" = "execution"
          "product" = "data_management"
        }
        k8s_taints = [
          {
            key      = "purpose",
            value    = "execution",
            "effect" = "NO_SCHEDULE"
          }
        ]
      }
    }
    enable_gpu_node_groups = false
    gpu_node_groups = {
      gpuexecnodes = {
        node_group_name   = "gpuexecnodes"
        instance_types    = ["g5.2xlarge"]
        capacity_type     = "ON_DEMAND"
        max_size          = 3
        min_size          = 1
        block_device_name = "/dev/sda1"
        volume_size       = 200
        driver_version    = "595.71.05"
        k8s_labels = {
          "purpose" = "gpu"
          "product" = "data_management"
        }
        k8s_taints = [
          {
            key      = "purpose",
            value    = "gpu",
            "effect" = "NO_SCHEDULE"
          },
          {
            key      = "nvidia.com/gpu",
            value    = "",
            "effect" = "NO_SCHEDULE"
          }
        ]
      }
    }
  }
}

variable "vpc_cni_addon_configuration" {
  description = "A YAML string of the configuration values to be applied to the AWS VPC CNI addon. For a list of valid configuration values run `aws eks describe-addon-configuration` for the vpc-cni, as described here: https://docs.aws.amazon.com/cli/latest/reference/eks/describe-addon-versions.html)"
  type        = string
  default     = <<-YAML
    enableNetworkPolicy: "true"
    YAML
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
  description = <<-EOT
    Configuration of ingress-nginx deployed as helm release.
      enable: Deploy ingress-nginx.
      helm_repository: (optional) URL of the helm chart repository.
      helm_version: (optional) Version of the helm chart.
      chart_values: (optional) YAML string overriding the default values.yaml of the chart.
  EOT
  default = {
    enable = false
  }
}

variable "cloudwatch_observability_config" {
  type = object({
    enable           = bool
    retention_period = number
  })
  description = <<-EOT
    Configuration of the AWS EKS add-on amazon-cloudwatch-observability.
      enable: Deploy the add-on.
      retention_period: Retention in days of the add-on log groups.
  EOT
  default = {
    enable           = false
    retention_period = 30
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
  description = <<-EOT
    Configuration of the Traefik ingress controller, deployed in front of ingress-nginx when using chain mode.
      enable: Deploy Traefik.
      chain_mode: (optional) Chain Traefik in front of ingress-nginx; defaults to false.
      helm_repository: (optional) URL of the helm chart repository.
      helm_version: (optional) Version of the helm chart.
      chart_values: (optional) YAML string overriding the default values.yaml of the chart.
  EOT
  default = {
    enable = false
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
  description = <<-EOT
    Configuration of cluster-autoscaler deployed as helm release.
      enable: (optional) Deploy cluster-autoscaler; defaults to true.
      helm_repository: (optional) URL of the helm chart repository.
      helm_version: (optional) Version of the helm chart.
      chart_values: (optional) YAML string overriding the default values.yaml of the chart.
  EOT
  default     = {}
}

variable "coredns_config" {
  type = object({
    enable               = optional(bool, true)
    configuration_values = optional(string, null)
  })
  description = <<-EOT
    Configuration of the AWS EKS add-on coredns.
      enable: (optional) Deploy the add-on; defaults to true.
      configuration_values: (optional) JSON/YAML add-on configuration following the add-on configuration schema.
  EOT
  default = {
    enable = true
  }
}

variable "efs_csi_config" {
  type = object({
    enable = optional(bool, true)
  })
  description = <<-EOT
    Configuration of the AWS EKS add-on efs csi.
      enable: (optional) Deploy the add-on; defaults to true.
  EOT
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
  description = <<-EOT
    Configuration of the AWS EKS add-on aws-mountpoint-s3-csi-driver.
      enable: (optional) Deploy the add-on; defaults to false.
      configuration_values: (optional) JSON/YAML add-on configuration following the add-on configuration schema.
  EOT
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
  description = <<-EOT
    Configuration of the AWS load balancer controller deployed as helm release.
      enable: (optional) Deploy the controller; defaults to false.
      helm_repository: (optional) URL of the helm chart repository.
      helm_version: (optional) Version of the helm chart.
      chart_values: (optional) YAML string overriding the default values.yaml of the chart.
  EOT
  default = {
    enable = false
  }
}

variable "gpu_operator_config" {
  type = object({
    enable          = optional(bool, true)
    helm_repository = optional(string, "https://helm.ngc.nvidia.com/nvidia")
    helm_version    = optional(string, "v26.3.2")
    chart_values = optional(string, <<-YAML

    YAML
    )
  })
  description = <<-EOT
    Configuration of the NVIDIA GPU operator deployed as helm release.
      enable: (optional) Deploy the GPU operator; defaults to true.
      helm_repository: (optional) URL of the helm chart repository.
      helm_version: (optional) Version of the helm chart.
      chart_values: (optional) YAML string overriding the default values.yaml of the chart.
  EOT
  default = {
    enable = false
  }
}

variable "cloudwatch_retention" {
  description = "Retention period for CloudWatch logs"
  type        = number
  default     = 7
}

variable "bucket_logging_retention" {
  description = "Retention in days of the S3 access logs stored in the logging bucket"
  type        = number
  default     = 7
}

variable "aws_managed_kms" {
  type        = bool
  description = "Flag for using AWS managed KMS keys instead of customer managed KMS keys for EKS resources, cloudwatch log groups and S3 bucket logs."
  default     = false
}

variable "license_server" {
  description = <<-EOT
    Configuration of the license server EC2 instance.
      enable: (optional) Deploy the license server; defaults to false.
      instance_type: (optional) EC2 instance type; defaults to t3a.large.
      codemeter: (optional) Download URL of the CodeMeter runtime installed on the instance.
  EOT
  type = object({
    enable        = optional(bool, false)
    instance_type = optional(string, "t3a.large")
    codemeter     = optional(string, "https://www.wibu.com/support/user/user-software/file/download/15803.html?tx_wibudownloads_downloadlist%5BdirectDownload%5D=directDownload&tx_wibudownloads_downloadlist%5BuseAwsS3%5D=0&cHash=8dba7ab094dec6267346f04fce2a2bcd")
  })
  default = {
    enable        = true
    instance_type = "t3a.large"
    codemeter     = "https://www.wibu.com/support/user/user-software/file/download/15803.html?tx_wibudownloads_downloadlist%5BdirectDownload%5D=directDownload&tx_wibudownloads_downloadlist%5BuseAwsS3%5D=0&cHash=8dba7ab094dec6267346f04fce2a2bcd"
  }
}

variable "patching" {
  description = <<-EOT
    Configuration of OS patching with AWS Systems Manager Patch Manager.
      enable: (optional) Enable patching; defaults to false.
      maintainance_duration: (optional) Duration in hours of the maintenance window; defaults to 3.
      scan_schedule: (optional) Cron expression of the patch scan; defaults to cron(0 0 * * ? *).
      install_schedule: (optional) Cron expression of the patch installation; defaults to cron(0 3 * * ? *).
      ssm_logs_retention: (optional) Retention in days of the SSM logs.
  EOT
  type = object({
    enable                = optional(bool, false)
    maintainance_duration = optional(number, 3)
    scan_schedule         = optional(string, "cron(0 0 * * ? *)")
    install_schedule      = optional(string, "cron(0 3 * * ? *)")
    ssm_logs_retention    = optional(number)
  })
  default = {
    enable                = false
    maintainance_duration = 3
    scan_schedule         = "cron(0 0 * * ? *)"
    install_schedule      = "cron(0 3 * * ? *)"
  }
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
  default = {
    managed_by = "terraform"
    PRODUCT    = "SIMPHERA"
  }
}
