# dSPACE Cloud Products Reference Architecture for AWS

dSPACE offers a variety of cloud-deployable products. These products require the same basic infrastructure resources, such as VPC, Kubernetes, and S3 buckets. Additionally, for various products, specific cloud infrastructure resources may be required. This repository is used for deployment of such products to the AWS cloud provider via Terraform.

SIMPHERA is the umbrella product of the dSPACE cloud offering. Data management is a part of SIMPHERA and is deployed by this reference architecture together with the shared infrastructure.

Helm charts needed for deployment of dSPACE products are not contained in this repository.

You can use the reference architecture as a starting point for your installation of dSPACE Cloud Products to AWS. You can use the reference architecture as it is and only have to configure few individual values. If you have special requirements feel free to adapt the architecture to your needs. For example, the reference architecture does not contain any kind of VPN connection to a private, on-premise network because this is highly user specific. But the reference architecture is configured in such a way that the ingress points are available in the public internet.

Each deployment of this Terraform configuration creates one infrastructure, identified by the variable `infrastructure_name`. If you need several environments, e.g. one for _production_ and one for _testing_, deploy the configuration once per environment with a separate Terraform state and a separate `infrastructure_name`.

## Architecture

The following figure shows the main resources of the architecture:
![Cloud Products Reference Architecture for AWS](AWSReferenceArchitecture.svg)

The following figure shows the main resources used for the SIMPHERA product:
![SIMPHERA Reference Architecture for AWS](AWSSimpheraReferenceArchitecture.svg)

The following figure shows the main resources used for Data management:
![Data management Reference Architecture for AWS](AWSDataManagementReferenceArchitecture.svg)

The main building block of the dSPACE Cloud Products reference architecture for AWS is the Amazon EKS cluster.
The cluster contains managed node groups, which are configured in the variable `eks`. The default configuration contains the following groups:

| Node Group Description | Taints | Labels |
| ---------------------- | ------ | ------ |
| group reserved for SIMPHERA and Data management services and other auxiliary third-party services like Keycloak, nginx, etc. (`default`) |  | <ul><li>`kubernetes.io/os: linux`</li><li>`product: data_management`</li></ul> |
| group for the executors that perform the testing of the system under test or for jobs scheduled by Data management (`execnodes`) | <ul><li>`purpose: execution; effect: NoSchedule`</li></ul> | <ul><li>`kubernetes.io/os: linux`</li><li>`purpose: execution`</li><li>`product: data_management`</li></ul> |
| group used for the execution of tests, simulations or Data management jobs that require GPU (`gpuexecnodes`). It is only created if `eks.enable_gpu_node_groups` is `true`. A separate group can be defined for each required NVIDIA driver version. | <ul><li>`purpose: gpu; effect: NoSchedule`</li><li>`nvidia.com/gpu; effect: NoSchedule`</li></ul> | <ul><li>`kubernetes.io/os: linux`</li><li>`purpose: gpu`</li><li>`product: data_management`</li><li>`gpu-driver: '__DRIVER_VERSION__'`</li></ul> |

The data for SIMPHERA projects and the user data of Keycloak are stored in an Amazon RDS PostgreSQL instance, configured in the variable `database`.
If your Data management installation has the Similarity Search feature enabled, embedding tags can be stored in an Amazon OpenSearch Service domain (`data_management.opensearch`).
Executors and Data management jobs need licenses to execute tests, simulations and the imports/processing/tagging of recordings.
They obtain the licenses from a license server.
The license server is deployed on an EC2 instance (`license_server`).
For the initial setup of the license server, several files need to be exchanged between an administration PC and the license server.
These files are exchanged via a non-public S3 bucket that can be read and written from the administration PC and the license server.
Data management recordings, test results and some static web files are stored in non-public Amazon S3 buckets, configured in the list `data_management.buckets`.
Access logs of the S3 buckets are written to a separate logging bucket.
Optionally, the resources can be backed up with AWS Backup, see [Backup and Restore S3](#backup-and-restore-s3) and [Backup and Restore (Data management)](#backup-and-restore-data-management).

## Billable Resources and Services

Charges may apply for the following AWS resources and services:

| Service | Description | Product | Mandatory? |
| ------- | ----------- | ------- | ---------- |
| Amazon Elastic Kubernetes Service | A Kubernetes cluster required to run dSPACE Cloud Products. | SIMPHERA / Data management | Yes |
| Amazon Virtual Private Cloud | Virtual network for dSPACE Cloud Products. If Terraform creates the VPC, its flow logs are written to CloudWatch. | SIMPHERA / Data management | Yes |
| Elastic Load Balancing | A network load balancer used to access deployed services, created by the ingress controller. | SIMPHERA / Data management | Yes |
| Amazon EC2 Auto Scaling | Automatically scales compute nodes if the capacity is exhausted. | SIMPHERA / Data management | Yes |
| Amazon Relational Database | Project and authorization data is stored in an Amazon RDS for PostgreSQL instance. | SIMPHERA | Yes |
| Amazon Simple Storage Service | Binary artifacts, recordings and static data are stored in S3 buckets. A separate bucket stores the access logs. | SIMPHERA / Data management | Yes |
| AWS Key Management Service (AWS KMS) | Encryption for Kubernetes secrets, CloudWatch log groups, S3 access logs and the backup vault is enabled by default. | SIMPHERA / Data management | Yes |
| Amazon Elastic Compute Cloud | Optionally, you can deploy a dSPACE license server on an EC2 instance. Alternatively, you can deploy the server on external infrastructure. For additional information, please contact our support team. | SIMPHERA / Data management | |
| Amazon Elastic Block Store | Block storage volumes used for EC2 volumes or as persistent volumes in the Kubernetes cluster. | SIMPHERA / Data management | Yes |
| Amazon OpenSearch Service | Database service for storing embedding tags, used by the Data management embedding service and the Similarity Search feature. | Data management | |
| AWS Secrets Manager | Stores the credentials of the PostgreSQL database and the OpenSearch master user. | SIMPHERA / Data management | Yes |
| AWS Backup | Backs up the RDS instance, S3 buckets and persistent volumes. | SIMPHERA / Data management | |
| Amazon CloudWatch | Metrics and container logs to CloudWatch. It is recommended to deploy the dSPACE monitoring stack in Kubernetes. | SIMPHERA / Data management | |
| AWS Systems Manager | Patch Manager for the operating system patching of the license server and the EKS nodes. | SIMPHERA / Data management | |

### AWS Regions Supported

dSPACE Cloud Products rely on a set of core AWS services that are included in all AWS Region launches. For GPU-based workloads and other node configurations, users must verify the availability of the required EC2 instance types in the selected region.

## Usage Instructions

To create the AWS resources that are required for operating the dSPACE Cloud Products from your local administration PC, you need to accomplish the following tasks:

1. install Terraform on your local administration PC
2. register an AWS account where the resources needed for dSPACE Cloud Products are created
3. create an IAM user with least privileges required to create the resources for dSPACE Cloud Products

   - to deploy all products use [deploy_all_policy.json](./templates/least_permissions/deploy_all_policy.json)
   - for SIMPHERA deployment use [deploy_simphera_policy.json](./templates/least_permissions/deploy_simphera_policy.json)
   - for Data management deployment use [deploy_ivs_policy.json](./templates/least_permissions/deploy_ivs_policy.json)

4. create security credentials for that IAM user
5. request service quota increase for gpu instances if needed
6. create non-public S3 bucket for Terraform state
7. create IAM policy that gives the IAM user access to the S3 bucket
8. clone this repository onto your local administration PC
9. create Secrets manager secrets
10. adjust Terraform variables to match your usage
11. apply Terraform configuration
12. connect to the Kubernetes cluster

### Install Terraform

This reference architecture is provided as a [Terraform](https://terraform.io/) configuration. Terraform is an open-source command line tool to automatically create and manage cloud resources. A Terraform configuration consists of various `.tf` text files. These files contain the specifications of the resources to be created in the cloud infrastructure. That is the reason why this approach is called _infrastructure-as-code_. The main advantage of this approach is _reproducibility_ because the configuration can be maintained in a source control system such as Git.

Terraform uses _variables_ to make the specification configurable. The concrete values for these variables are specified in `.tfvars` files. So it is the task of the administrator to fill the `.tfvars` files with the correct values. This is explained in more detail in a later chapter.

Terraform has the concept of a _state_. On the one hand side there are the resource specifications in the `.tf` files. On the other hand there are the resources in the cloud infrastructure that are created based on these files. Terraform needs to store _mapping information_ which element of the specification belongs to which resource in the cloud infrastructure. This mapping is called the _state_. In general you could store the state on your local hard drive. But that is not a good idea because in that case nobody else could change some settings and apply these changes. Therefore the state itself should be stored in the cloud.

### Request service quota for gpu computing instances

If you want to run [AURELION](https://www.dspace.com/en/pub/home/products/sw/experimentandvisualization/aurelion_sensor-realistic_sim.cfm) with your SIMPHERA solution or any other workload that requires gpus such as annotation tasks in Data management, you need to add gpu instances to your cluster.

In case you want to add a gpu node pool to your AWS infrastructure, you might have to increase the [quota](https://docs.aws.amazon.com/servicequotas/latest/userguide/intro.html) for the gpu instance type you have selected. Per default, the Cloud Products Reference Architecture for AWS uses g5.2xlarge instances. The quota [_Running On-Demand G and VT instances_](https://console.aws.amazon.com/servicequotas/home/services/ec2/quotas/L-DB2E81BA) sets the maximum number of vCPUs assigned to the Running On-Demand G and VT instances for a specific AWS region. Every g5.2xlarge instance has 8 vCPUs, which is why the quota has to be at least 8 for the AWS region where you want to deploy the instances.

### Create Security Credentials <a name="awsprofile"></a>

You can create [security credentials](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_access-keys.html#Using_CreateAccessKey) for that IAM user with the AWS console.
Terraform uses these security credentials to create AWS resources on your behalf.

On your administration PC you need to install the [Terraform](https://terraform.io/) command and the [AWS CLI](https://aws.amazon.com/cli/).
To [configure your aws account](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-quickstart.html) run the following command:

```bash
aws configure --profile <profile-name>

AWS Access Key ID [None]: *********
AWS Secret Access Key [None]: *******
Default region name [None]: eu-central-1
Default output format [None]: json
```

If you have been provided with session token, you can add it via following command:

```bash
aws configure set aws_session_token "<your_session_token>" --profile <profile-name>
```

Access credentials are typically stored in `~/.aws/credentials` and configurations in `~/.aws/config`.
There are [various ways](https://registry.terraform.io/providers/hashicorp/aws/latest/docs#authentication-and-configuration) on how to authenticate, to run Terraform.
This depends on your specific setup.
The AWS provider of this configuration does not select a profile or region itself, so select them with environment variables, e.g. `AWS_PROFILE` and `AWS_REGION`:

```powershell
$env:AWS_PROFILE = "<profile-name>"
$env:AWS_REGION = "eu-central-1"
```

Verify connectivity and your access credentials by executing following command:

```bash
aws sts get-caller-identity

{
    "UserId": "REWAYDCFMNYCPKCWRZEHT:JohnDoe@dspace.com",
    "Account": "592245445799",
    "Arn": "arn:aws:sts::592245445799:assumed-role/AWSReservedSSO_AdministratorAccess_vmcbaym7ueknr9on/JohnDoe@dspace.com"
}
```

### Create State Bucket

As mentioned before, Terraform stores the state of the resources it creates within an S3 bucket.
The bucket name needs to be globally unique.

After you have created the bucket, you need to link it with Terraform:
To do so, please make a copy of the file `state_backend.tf.example`, name it `state_backend.tf` and open the file in a text editor. With this backend configuration, Terraform stores the state as a given `key` in the given S3 `bucket` you have created before.

```hcl
terraform {
  backend "s3" {
    #The name of the bucket to be used to store the terraform state. You need to create this container manually.
    bucket = "terraform-state"

    #The name of the file to be used inside the container to be used for this terraform state.
    key = "simphera.tfstate"

    #The region of the bucket.
    region = "eu-central-1"

    #AWS profile to use
    profile = "<profile-name>"
  }
}
```

Important: It is highly recommended to [enable server-side encryption of the state file](https://www.terraform.io/language/settings/backends/s3). Encryption is not enabled per default.

### Create IAM Policy for State Bucket

Create the following [IAM policy for accessing the Terraform state bucket](https://www.terraform.io/language/settings/backends/s3#s3-bucket-permissions) and assign it to the IAM user:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "<your_account_arn>"
            },
            "Action": "s3:ListBucket",
            "Resource": "arn:aws:s3:::terraform-state"
        },
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "<your_account_arn>"
            },
            "Action": [
                "s3:GetObject",
                "s3:PutObject"
            ],
            "Resource": "arn:aws:s3:::terraform-state/<storage_key_state_backend>"
        }
    ]
}
```

Your account ARN (Amazon Resource Number) is in the output of `aws sts get-caller-identity` command.

### Create Secrets Manager Secrets

You have to provide the name of the certain secrets in your Terraform variables.
To create required secrets, follow these instructions.

#### PostgreSQL (SIMPHERA)

Username and password for the PostgreSQL database are stored in AWS Secrets Manager.
Before you let Terraform create AWS resources, you need to manually create a Secrets Manager secret that stores the password.
It is recommended to create individual secrets per deployment (e.g. production and staging).
To create the secret, open the Secrets Manager console and click the button `Store a new secret`.
As secret type choose `Other type of secret`.
The password must contain from 8 to 128 characters and must not contain any of the following: / (slash), '(single quote), "(double quote) and @ (at sign).
Open the Plaintext tab and paste the following JSON object and enter your password:

```json
{
  "postgresql_password": "<your password>"
}
```

Alternatively, you can create the secret with the following Powershell script:

```powershell
$region = "<your region>"
$postgresqlCredentials = @"
{
    "postgresql_password" : "<your password>"
}
"@ | ConvertFrom-Json | ConvertTo-Json -Compress
$postgresqlCredentials = $postgresqlCredentials -replace '([\\]*)"', '$1$1\"'
aws secretsmanager create-secret --name <secret name> --secret-string $postgresqlCredentials --region $region
```

On the next page you can define a name for the secret.
Automatic credentials rotation is currently not supported by SIMPHERA or Data management.

#### OpenSearch (Data management)

Master username and master password for the OpenSearch domain are stored in AWS Secrets Manager.
Before you let Terraform create AWS resources, you need to manually create a Secrets Manager secret that stores the username and password.
It is recommended to create individual secrets per deployment (e.g. production and staging).
To create the secret, open the Secrets Manager console and click the button `Store a new secret`.
As secret type choose `Other type of secret`.
The password must be at least 8 characters long and contain at least one uppercase letter, one lowercase letter, one number, and one special character.
Open the Plaintext tab and paste the following JSON object and enter your username and password:

```json
{
  "master_user": "your_username",
  "master_password": "your_password"
}
```

### Adjust Terraform Variables

For your configuration, please rename the template file `terraform.tfvars.example` to `terraform.tfvars` and open it in a text editor.
This file contains all variables that are configurable including documentation of the variables. Please adapt the values before you deploy the resources.

For example, adapt the name of the secret used for PostgreSQL, related to the SIMPHERA product:

```diff
database = {
-  "secret_name": "simphera-db-secret"
+  "secret_name": "<secret name>"
}
```

and the name of the secret used for OpenSearch, related to Data management:

```diff
data_management = {
  "opensearch": {
    "enable": true,
-    "master_user_secret_name": "opensearch-master-user"
+    "master_user_secret_name": "<secret name>"
  }
}
```

#### Set Data management S3 buckets

The S3 buckets of Data management are defined by the list `data_management.buckets`. Each entry has the following keys:

- `create`: Creates the bucket.
- `name`: Name of the bucket. It has to be globally unique.
- `versioning`: Enables object versioning. This is required for the backup of the bucket.
- `logging`: Enables server access logging to the logging bucket.
- `noncurrent_version_expiration_days`: (optional) Number of days after which noncurrent object versions expire. It requires `versioning`.
- `backup`: (optional) Backup configuration of the bucket, see [Backup and Restore S3](#backup-and-restore-s3).

```hcl
data_management = {
  buckets = [
    {
      create     = true
      name       = "my-data-storage"
      versioning = true
      logging    = true
      noncurrent_version_expiration_days = 30
    }
  ]
}
```

### Setting Up Service-Linked Role for First-Time OpenSearch Domain Creation in an AWS Account

Amazon OpenSearch requires a service-linked role named `AWSServiceRoleForAmazonOpenSearchService` to access resources within your VPC. If you're creating an Amazon OpenSearch domain for the first time in a new AWS account, this role may not yet exist. Before proceeding, check whether this role already exists in your account. If it doesn't, you can manually create it via the AWS Console:

1. Navigate to IAM in the AWS Console.
2. Click Create Role.
3. Select **AWS service** as the trusted entity type.
4. Choose **Amazon OpenSearch Service** from the list.
5. Proceed with the default settings and create the role.

You can also create the role via the AWS CLI:

```sh
aws iam create-service-linked-role  --aws-service-name opensearchservice.amazonaws.com --profile <profile_name>
```

### Apply Terraform Configuration

Before you can deploy the resources to AWS you have to initialize Terraform:

```sh
terraform init
```

Afterwards you can deploy the resources:

```sh
terraform apply
```

Terraform automatically loads the variables from your `terraform.tfvars` variable definition file.
Installation times may vary, but it is expected to take up to 30 min to complete the deployment.
The EKS add-ons depend on the managed node group(s), so the add-on deployment starts after the worker nodes are available.
Default timeout for node/addon deployment is 20 minutes, so please be patient.
It is recommended to use AWS `admin` account, or ask your AWS administrator to assign necessary IAM roles and permissions to your user.

If the required service-linked role `AWSServiceRoleForAmazonOpenSearchService` is not manually created beforehand, setting up an Amazon OpenSearch domain for the first time in a new AWS account using Terraform may result in the following error:

>**<span style="color:red">Error:</span>** creating OpenSearch Domain: ValidationException: Before you can proceed, you must enable a service-linked role to give Amazon OpenSearch Service permissions to access your VPC.

This issue arises because, in a new AWS account, the required service-linked role may not be created in time during the initial Terraform run, causing the domain provisioning to fail.

Simply run `terraform apply` again. On the second attempt, the required service-linked role will already be in place, and the OpenSearch domain should be provisioned successfully.

### Destroy Infrastructure

Resources that contain data, i.e. the database, S3 storage, and the recovery points in the backup vault are protected against unintentional deletion.
> [!WARNING]
> **If you continue with the procedure described in this section, your data will be irretrievably deleted**.

The script [pre_destroy.ps1](./scripts/pre_destroy.ps1) deletes the resources that contain data or that Terraform cannot delete on its own. `terraform destroy` can take a while and data can be written to these resources again in the meantime, e.g. S3 objects or recovery points in the backup vault. Therefore the script deletes the resources itself instead of only preparing them for deletion. It reads the deployed resources from the Terraform state and

1. scales down the Kubernetes workloads and deletes load balancer services, ingresses and persistent volume claims,
2. deletes the RDS DB instance, including a final snapshot if `database.enable_deletion_protection` is set,
3. terminates the license server,
4. deletes all S3 buckets including their objects, object versions and delete markers,
5. deletes the AWS Backup vault including all recovery points.

Without the parameter `-Execute` the script only prints what it would do:

```powershell
./scripts/pre_destroy.ps1 -Profile <profile_name>
./scripts/pre_destroy.ps1 -Profile <profile_name> -Execute
```

After the script has run with `-Execute`, delete the remaining infrastructure resources via Terraform. The resources deleted by the script are removed from the Terraform state when `terraform destroy` refreshes it:

```sh
terraform destroy
```

### Connect to Kubernetes Cluster

This deployment contains a managed Kubernetes cluster (EKS).
In order to use command line tools such as `kubectl` or `helm` you need a _kubeconfig_ configuration file.
You can update your _kubeconfig_ using the [aws cli update-kubeconfig command](https://awscli.amazonaws.com/v2/documentation/api/latest/reference/eks/update-kubeconfig.html):

```bash
aws eks --region <region> update-kubeconfig --name <cluster_name> --kubeconfig <filename>
```

The cluster name is available in the Terraform output `eks_cluster_id`.

## Backup and Restore S3

The backup of the S3 buckets is performed by AWS Backup. It is enabled per bucket and requires versioning of the bucket, which is a requirement for point-in-time recovery:

```hcl
data_management = {
  buckets = [
    {
      create     = true
      name       = "my-data-storage"
      versioning = true
      logging    = true
      backup = {
        enable               = true
        retention_days       = 35
        schedule             = "cron(0 3 * * ? *)"
        start_window_minutes = 60
      }
    }
  ]
}
```

- `retention_days`: Retention in days of the recovery points. Defaults to 35.
- `schedule`: Schedule as cron expression in UTC. Defaults to daily at 03:00.
- `start_window_minutes`: Minutes after the scheduled time within which the backup job must start. Defaults to 60.

The recovery points are stored in the backup vault `<infrastructure_name>-backup`, see the Terraform output `backup_vault`. The names of all buckets managed by Terraform are available in the output `managed_buckets`.

To restore the S3 buckets to an older version you need to create an IAM role that has proper permissions:

```powershell
$rolename = "restore-role"
$trustrelation = @"
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": ["sts:AssumeRole"],
      "Effect": "allow",
      "Principal": {
        "Service": ["backup.amazonaws.com"]
      }
    }
  ]
}
"@
echo $trustrelation > trust.json
aws iam create-role --role-name $rolename --assume-role-policy-document file://trust.json --description "Role to restore"
aws iam attach-role-policy --role-name $rolename --policy-arn="arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore"
aws iam attach-role-policy --role-name $rolename --policy-arn="arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
$rolearn=aws iam get-role --role-name $rolename --query 'Role.Arn'
```

Restoring an S3 bucket can be done via Powershell as described in the remainder:
You can restore the S3 data in-place, into another existing bucket, or into a new bucket.

```powershell
$uuid = New-Guid
$metadata = @"
{
  "DestinationBucketName": "DESTINATION_BUCKET_NAME",
  "NewBucket": "true",
  "RestoreTime": "2022-06-20T23:45:00.000Z",
  "Encrypted": "false",
  "CreationToken": "$uuid"
}
"@
$metadata = $metadata -replace '([\\]*)"', '$1$1\"'
aws backup start-restore-job `
--recovery-point-arn "arn:aws:backup:eu-central-1:012345678901:recovery-point:continuous:simphera-infra-backup-0f51c39b" `
--iam-role-arn $rolearn `
--metadata $metadata
```

Alternatively, you can [restore the S3 data via the AWS console](https://docs.aws.amazon.com/aws-backup/latest/devguide/restoring-s3.html).

## Backup and Restore (Data management)

Backups are configured per component. All backups are stored in the same AWS Backup vault `<infrastructure_name>-backup`, which is created as soon as at least one backup is enabled:

| Component | Variable | Restore |
| --------- | -------- | ------- |
| RDS PostgreSQL database | `database.backup` | [Restore RDS database](#restore-rds-database) |
| S3 buckets | `data_management.buckets[].backup` | [Backup and Restore S3](#backup-and-restore-s3) |
| EBS volumes of persistent volumes, e.g. MongoDB | `data_management.pvc_backup` | [Restore MongoDB EBS volume](#restore-mongodb-ebs-volume) |
| OpenSearch indices | automated snapshots of the Amazon OpenSearch Service | [Restore AWS OpenSearch Service indices](#restore-aws-opensearch-service-indices) |

All AWS Backup configurations support the keys `retention_days` (default 35), `schedule` (cron expression in UTC, default daily at 03:00) and `start_window_minutes` (default 60).

To enable the backup of the persistent volumes, set `data_management.pvc_backup.enable` in your `.tfvars` file:

```hcl
data_management = {
  pvc_backup = {
    enable = true
  }
}
```

Terraform creates the storage class `gp3-backup` in the cluster. The EBS volumes of persistent volume claims that use this storage class are tagged with `simphera-backup=<infrastructure_name>-pvc` and are backed up by AWS Backup. Configure the Data management components, e.g. MongoDB, to use the storage class `gp3-backup` for their persistent volume claims.

### Restore RDS database

Besides the AWS Backup recovery points, `database.backup.native_retention_days` and `database.backup.native_window` configure the native RDS automated backups, which allow a point-in-time recovery. Restore the database either from a recovery point of the backup vault or from an automated backup with the [AWS console](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_RestoreFromSnapshot.html). Restoring creates a new database instance, so you need to adapt the endpoint used by your applications.

### Restore MongoDB EBS volume

To restore the MongoDB EBS volume, you can use the [restore_mongodb.ps1](scripts/restore_mongodb.ps1) script.
First find an EBS snapshot ARN in the backup vault (terraform output `backup_vault`) in the AWS console.

Then run the script in a PowerShell console, for example:

```powershell
./restore_mongodb.ps1 -clusterid "simphera-infra" -snapshot_arn "arn:aws:ec2:eu-central-1::snapshot/snap-0123456789a" -rolearn "arn:aws:iam::012345678901:role/restorerole" -profile "profile-1" -region "eu-central-1" -kubeconfig "C:\Users\user1\.kube\clusterid\config" -ivs_release_name "<release_name>" -namespace "<k8s_namespace>"
```

The parameter `-clusterid` is the output `eks_cluster_id`, `-namespace` is the value of `data_management.k8s_namespace` and `-ivs_release_name` is the name of the Helm release of Data management.

### Restore data/raw-data s3 bucket

For restoring backup of data or raw-data S3 buckets refer to [Backup and Restore S3](#backup-and-restore-s3) and to the [SIMPHERA Administration manual](https://www.dspace.com/en/pub/home/support/kb/supkbspecial/simphdocs/simphadmin.cfm), section `Protecting MinIO Data Using AWS S3` subsection `Restoring data`.

### Restore AWS OpenSearch Service indices

Connect to one of the EKS node shell.
Get list of all available snapshots you want to restore:

```
curl -XGET -u 'USERNAME:PASSWORD' 'https://OPENSEARCH_DOMAIN/_cat/snapshots/cs-automated-enc?v'
```

Run command to close index you wish to restore:

```
curl -XPOST -u 'USERNAME:PASSWORD' 'https://OPENSEARCH_DOMAIN/INDEX_NAME/_close'
```

Run command to restore certain index:

```
curl -XPOST -u 'USERNAME:PASSWORD' 'https://OPENSEARCH_DOMAIN/_snapshot/cs-automated-enc/SNAPSHOT_ID/_restore?wait_for_completion' -H 'Content-Type: application/json' -d'
{
  "indices": "INDEX_NAME"
}
'
```

Run command to open index you restored:

```
curl -XPOST -u 'USERNAME:PASSWORD' 'https://OPENSEARCH_DOMAIN/INDEX_NAME/_open'
```

The OpenSearch domain endpoint is available in the output `opensearch_domain_endpoint`.

## Encryption

Encryption is enabled at all AWS resources that are created by Terraform. If `aws_managed_kms` is `true`, AWS managed KMS keys are used instead of the customer managed KMS keys.

- EKS/secrets
  - encrypted using Customer managed KMS key created at [kms.tf](./modules/eks/kms.tf)
- PostgreSQL database
  - RDS DB instance storage is encrypted at rest
- S3 buckets
  - the logging bucket is encrypted by Server-side encryption with AWS Key Management Service keys (SSE-KMS), the Customer managed KMS key is created at [logging.tf](./logging.tf)
  - the Data management buckets use the S3 default encryption
- OpenSearch
  - encrypted at rest and node-to-node encryption, HTTPS with TLS 1.2 or higher is enforced
- EBS volumes attached to EC2 instances
  - encrypted using AWS managed KMS key of alias `aws/ebs`
- CloudWatch logs
  - encrypted using Customer managed KMS key created at [logging.tf](./logging.tf)
- Backup Vault
  - encrypted using Customer managed KMS key created at [backup.tf](./backup.tf)

## Monitoring and Observability

This reference architecture can provision AWS CloudWatch observability for the EKS cluster so you can monitor infrastructure health and performance through Container Insights dashboards, and it also provides custom SIMPHERA-specific CloudWatch dashboards for application-level monitoring.

### Enable CloudWatch Observability

CloudWatch observability is controlled by variable `cloudwatch_observability_config` in [variables.tf](./variables.tf). Configure it in your `.tfvars` file:

```hcl
cloudwatch_observability_config = {
  enable           = true
  retention_period = 30
}
```

Configuration keys:

- `enable`: Enables or disables deployment of the `amazon-cloudwatch-observability` EKS add-on and Container Insights Dashboards.
- `retention_period`: Retention in days for CloudWatch Container Insights log groups created for the cluster.

### AWS Container Insights Infrastructure Monitoring

CloudWatch Container Insights can be used to collect, aggregate, and summarize metrics and logs for containerized applications and microservices.

When CloudWatch observability is enabled, Container Insights also exposes native EKS infrastructure monitoring dashboards in the CloudWatch console.

The infrastructure monitoring performance views include the following items:

| View | Widgets shown |
| ---- | ------------------------- |
| **Cluster** | <ul><li><strong>Cluster summary</strong>: Node status, Container restarts, Node CPU utilization, Node memory utilization</li><li><strong>Node performance</strong>: Filesystem utilization, Filesystem inodes utilization, Node network total bytes</li><li><strong>Node capacity and health</strong>: Number of ready nodes, Nodes error condition, Running pods per node, Allocatable pods on nodes utilization, Persistent volume count</li><li><strong>Pod utilization and networking</strong>: Pod CPU/memory utilization over pod and node limits, Pod network received/transmitted bytes, Container restarts</li><li><strong>Control plane</strong>: API server requests, REST client requests, API server admission controller duration, ETCD request duration, API server storage objects</li></ul> |
| **Namespaces** | <ul><li><strong>Namespace overview</strong>: Number of running pods, Pod CPU utilization, Pod memory utilization, Pod network bytes</li><li><strong>Pod limit and network indicators</strong>: Number of pods, Pod CPU utilization over pod limit, Pod memory utilization over pod limit, Network bytes</li></ul> |
| **Nodes** | <ul><li><strong>Node overview</strong>: Node status, Pods per node, CPU utilization, Memory utilization</li><li><strong>Resource utilization</strong>: Disk utilization, Network utilization</li><li><strong>Node conditions and capacity</strong>: Number of running pods, Number of containers, Node status conditions (disk pressure, memory pressure, ready, PID pressure), Pods capacity, Allocatable pods</li></ul> |
| **Pods** | <ul><li><strong>Pod overview</strong>: Number of containers, Number of running containers, Pod CPU utilization, Pod memory utilization</li><li><strong>Pod performance</strong>: Pod CPU/memory utilization over pod limit, Network RX, Network TX</li><li><strong>Pod state</strong>: Number of container restarts, Pod container status running, Pod container status terminated, Pod container status waiting, Pod container status waiting reason crashed</li></ul> |
| **Workloads** | <ul><li><strong>Workload overview</strong>: Number of containers, Number of running containers, Pod CPU utilization, Pod memory utilization</li><li><strong>Workload performance</strong>: Pod CPU/memory utilization over pod limit, Network RX, Network TX</li><li><strong>Workload state</strong>: Status ready, Status scheduled, Status unknown</li></ul> |
| **Containers** | <ul><li><strong>Container overview</strong>: CPU utilization Top, Memory utilization Top, Pod container status waiting, Page faults</li><li><strong>Container performance</strong>: CPU utilization over container limit, Memory utilization over container limit, Filesystem usage</li><li><strong>Container state</strong>: Containers running, Containers terminated, Containers waiting, Containers waiting because of crash</li></ul> |
| **Services** | <ul><li><strong>Service overview</strong>: Number of running pods, Number of container restarts, Pod CPU utilization, Pod memory utilization</li><li><strong>Service traffic and limits</strong>: Network received bytes, Network transmitted bytes, Pod CPU utilization over pod limit, Pod memory utilization over pod limit, Number of pods</li></ul> |

### CloudWatch Dashboards for SIMPHERA

The dashboard definitions are stored as templates in [templates/cloudwatch_dashboards](./templates/cloudwatch_dashboards).

The following dashboards are available for SIMPHERA observability:

| Dashboard | Widgets shown |
| --------- | ------------- |
| Jobs ([jobs.json](./templates/cloudwatch_dashboards/jobs.json)) | Agent Events Queue Count (Aborted, Aborting, Blocked, Deleting, Error, Executed, None, Pending, Processing), Total Agents, Agents by Agent Pool, Min Agent Count (by agent pool), Agent States (Total, Processing, Idle), Max Agent Count (by agent pool), Job States (raw logs), Jobscheduler Agent Events Queue Count, ScbT Job Events Queue Count, DRT Job Events Queue Count, Total Jobs, ScbT Job Events Queue, DRT Job Events Queue |
| License Usage ([license_usage.json](./templates/cloudwatch_dashboards/license_usage.json)) | Number of Licenses in Use, Max Used Licenses |
| Quicksearch Logs ([quicksearch_logs.json](./templates/cloudwatch_dashboards/quicksearch_logs.json)) | Interactive log search panel for executoragent pod logs with pod-name and free-text keyword filters |
| Kubernetes Events ([kubernetes-events.json](./templates/cloudwatch_dashboards/kubernetes-events.json)) | Log search panel for Kubernetes events from the Container Insights events log group, filtered by keyword and namespace |

Dashboard names follow the pattern `<infrastructure_name>-<dashboard>`, for example `simphera-infra-jobs`.

### AWS Cloudwatch monitoring solution cost

AWS Cloudwatch detailed breakdown and pricing can be found at links:
- [Cloudwatch pricing](https://aws.amazon.com/cloudwatch/pricing/)
- [Analyzing, optimizing, and reducing CloudWatch costs](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_billing.html)

Cost components by usage type:

![alt text](AWSMonitoringCost.jpg)

Cost estimation:

| Type | Cost Summary | Additional |
| --- | --- | --- |
| Logs | Application logs \+ Promethus logs = $13 \+ cost generated by executoragents | Offset $13 per month \+ \[Executor logs\] $28 \(DEBUG\) or $10 \(INFO\)  per processing agent \+ \[Executor metrics\] 25 per agent running \(processing or idle\) |
| Metrics | ~50$ per month \(for setups and usage similar to PROD\) | Offset $50 per month \+ $4 per Agent per month |
| Dashboards | 12$ \(4\*3$\) |  |
| Vended Logs | ~20$ per month  |  |
| Data Scanned | $0\.0063 per GB |  |

## List of tools with versions needed for dSPACE cloud products reference architecture deployment

| Tool name | Version |
| -- | -- |
| AWS CLI | >=2.10.0 |
| Helm | >=3.8.0 |
| Terraform | >=1.9.0 |
| kubectl | >=1.27.0 |

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | = 6.28.0 |
| <a name="requirement_helm"></a> [helm](#requirement\_helm) | = 3.3.0 |
| <a name="requirement_http"></a> [http](#requirement\_http) | = 3.6.3 |
| <a name="requirement_kubectl"></a> [kubectl](#requirement\_kubectl) | = 0.1.14 |
| <a name="requirement_kubernetes"></a> [kubernetes](#requirement\_kubernetes) | = 3.5.0 |
| <a name="requirement_tls"></a> [tls](#requirement\_tls) | = 4.4.2 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.28.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_data_management"></a> [data\_management](#module\_data\_management) | ./modules/simphera_data_management | n/a |
| <a name="module_eks"></a> [eks](#module\_eks) | ./modules/eks | n/a |
| <a name="module_k8s_eks_addons"></a> [k8s\_eks\_addons](#module\_k8s\_eks\_addons) | ./modules/k8s_eks_addons | n/a |
| <a name="module_simphera_common"></a> [simphera\_common](#module\_simphera\_common) | ./modules/simphera_common | n/a |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | terraform-aws-modules/vpc/aws | v5.8.1 |

## Resources

| Name | Type |
|------|------|
| [aws_backup_plan.pvc](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_plan) | resource |
| [aws_backup_plan.rds](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_plan) | resource |
| [aws_backup_plan.s3](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_plan) | resource |
| [aws_backup_selection.pvc](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_selection) | resource |
| [aws_backup_selection.rds](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_selection) | resource |
| [aws_backup_selection.s3](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_selection) | resource |
| [aws_backup_vault.backup](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/backup_vault) | resource |
| [aws_cloudwatch_log_group.ssm_install](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_log_group.ssm_scan](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_log_group.vpc_flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/cloudwatch_log_group) | resource |
| [aws_flow_log.vpc](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/flow_log) | resource |
| [aws_iam_instance_profile.license_server_profile](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_instance_profile) | resource |
| [aws_iam_policy.license_server](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_policy) | resource |
| [aws_iam_policy.vpc_flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_policy) | resource |
| [aws_iam_role.backup](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role) | resource |
| [aws_iam_role.license_server](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role) | resource |
| [aws_iam_role.vpc_flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.backup_kms](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.backup](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.license_server](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.vpc_flow_logs](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_instance.license_server](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/instance) | resource |
| [aws_kms_key.backup](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/kms_key) | resource |
| [aws_kms_key.cloudwatch_log_group](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/kms_key) | resource |
| [aws_kms_key.s3_logs_key](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/kms_key) | resource |
| [aws_s3_bucket.license_server](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.logs_bucket](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.bucket_lifecycle_configuration](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_logging.license_server_bucket_logging](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket_logging) | resource |
| [aws_s3_bucket_policy.license_server_bucket_ssl](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_policy.logs_bucket](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.logs_bucket](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.logs_bucket](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_security_group.license_server](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/security_group) | resource |
| [aws_ssm_maintenance_window.install](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window) | resource |
| [aws_ssm_maintenance_window.scan](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window) | resource |
| [aws_ssm_maintenance_window_target.install](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window_target) | resource |
| [aws_ssm_maintenance_window_target.scan](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window_target) | resource |
| [aws_ssm_maintenance_window_target.scan_eks_nodes](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window_target) | resource |
| [aws_ssm_maintenance_window_task.install](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window_task) | resource |
| [aws_ssm_maintenance_window_task.scan](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_maintenance_window_task) | resource |
| [aws_ssm_patch_baseline.production](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_patch_baseline) | resource |
| [aws_ssm_patch_group.patch_group](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/ssm_patch_group) | resource |
| [aws_vpc_security_group_egress_rule.license_server_all](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.license_server_eks](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_ami.amazon_linux_kernel5](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/ami) | data source |
| [aws_ami.gpu_ami](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/ami) | data source |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/availability_zones) | data source |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/caller_identity) | data source |
| [aws_iam_session_context.current](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/iam_session_context) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/region) | data source |
| [aws_subnets.private](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/subnets) | data source |
| [aws_subnets.public](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/subnets) | data source |
| [aws_vpc.preconfigured](https://registry.terraform.io/providers/hashicorp/aws/6.28.0/docs/data-sources/vpc) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_aws_load_balancer_controller_config"></a> [aws\_load\_balancer\_controller\_config](#input\_aws\_load\_balancer\_controller\_config) | Configuration of the AWS load balancer controller deployed as helm release.<br/>  enable: (optional) Deploy the controller; defaults to false.<br/>  helm\_repository: (optional) URL of the helm chart repository.<br/>  helm\_version: (optional) Version of the helm chart.<br/>  chart\_values: (optional) YAML string overriding the default values.yaml of the chart. | <pre>object({<br/>    enable          = optional(bool, false)<br/>    helm_repository = optional(string, "https://aws.github.io/eks-charts")<br/>    helm_version    = optional(string, "1.4.5")<br/>    chart_values = optional(string, <<-YAML<br/><br/>    YAML<br/>    )<br/>  })</pre> | <pre>{<br/>  "enable": false<br/>}</pre> | no |
| <a name="input_aws_managed_kms"></a> [aws\_managed\_kms](#input\_aws\_managed\_kms) | Flag for using AWS managed KMS keys instead of customer managed KMS keys for EKS resources, cloudwatch log groups and S3 bucket logs. | `bool` | `false` | no |
| <a name="input_bucket_logging_retention"></a> [bucket\_logging\_retention](#input\_bucket\_logging\_retention) | Retention in days of the S3 access logs stored in the logging bucket | `number` | `7` | no |
| <a name="input_cloudwatch_observability_config"></a> [cloudwatch\_observability\_config](#input\_cloudwatch\_observability\_config) | Configuration of the AWS EKS add-on amazon-cloudwatch-observability.<br/>  enable: Deploy the add-on.<br/>  retention\_period: Retention in days of the add-on log groups. | <pre>object({<br/>    enable           = bool<br/>    retention_period = number<br/>  })</pre> | <pre>{<br/>  "enable": false,<br/>  "retention_period": 30<br/>}</pre> | no |
| <a name="input_cloudwatch_retention"></a> [cloudwatch\_retention](#input\_cloudwatch\_retention) | Retention period for CloudWatch logs | `number` | `7` | no |
| <a name="input_cluster_autoscaler_config"></a> [cluster\_autoscaler\_config](#input\_cluster\_autoscaler\_config) | Configuration of cluster-autoscaler deployed as helm release.<br/>  enable: (optional) Deploy cluster-autoscaler; defaults to true.<br/>  helm\_repository: (optional) URL of the helm chart repository.<br/>  helm\_version: (optional) Version of the helm chart.<br/>  chart\_values: (optional) YAML string overriding the default values.yaml of the chart. | <pre>object({<br/>    enable          = optional(bool, true)<br/>    helm_repository = optional(string, "https://kubernetes.github.io/autoscaler")<br/>    helm_version    = optional(string, "9.52.1")<br/>    chart_values = optional(string, <<-YAML<br/><br/>    YAML<br/>    )<br/>  })</pre> | `{}` | no |
| <a name="input_coredns_config"></a> [coredns\_config](#input\_coredns\_config) | Configuration of the AWS EKS add-on coredns.<br/>  enable: (optional) Deploy the add-on; defaults to true.<br/>  configuration\_values: (optional) JSON/YAML add-on configuration following the add-on configuration schema. | <pre>object({<br/>    enable               = optional(bool, true)<br/>    configuration_values = optional(string, null)<br/>  })</pre> | <pre>{<br/>  "enable": true<br/>}</pre> | no |
| <a name="input_data_management"></a> [data\_management](#input\_data\_management) | Configuration of the SIMPHERA data management components (S3 buckets, OpenSearch).<br/>  enable: (optional) Deploy data management; defaults to true.<br/>  buckets[].create: Create the bucket.<br/>  buckets[].name: Name of the bucket; must follow the S3 bucket naming rules (3 to 63 lowercase letters, digits, hyphens and dots) and be unique in the list. With backup enabled, <infrastructure\_name>-backup-s3-<name> must not exceed 50 characters.<br/>  buckets[].versioning: Enable object versioning.<br/>  buckets[].logging: Enable server access logging to the logging bucket.<br/>  buckets[].noncurrent\_version\_expiration\_days: (optional) Days after which noncurrent object versions expire; requires versioning. Defaults to buckets[].backup.retention\_days if backup is enabled, otherwise versions are kept.<br/>  buckets[].backup.enable: (optional) Back up the bucket with AWS Backup, requires versioning; defaults to false.<br/>  buckets[].backup.retention\_days: (optional) Retention in days of the AWS Backup recovery points; defaults to 35.<br/>  buckets[].backup.schedule: (optional) AWS Backup schedule as cron expression in UTC; defaults to daily at 03:00.<br/>  buckets[].backup.start\_window\_minutes: (optional) Minutes after the scheduled time within which the AWS Backup job must start; defaults to 60.<br/>  opensearch.enable: Deploy an OpenSearch domain.<br/>  opensearch.domain\_name: Name of the OpenSearch domain; 3 to 28 lowercase letters, digits and hyphens, starting with a letter.<br/>  opensearch.engine\_version: OpenSearch engine version, e.g. OpenSearch\_2.17.<br/>  opensearch.instance\_type: Instance type of the data nodes.<br/>  opensearch.instance\_count: Number of data nodes.<br/>  opensearch.volume\_size: EBS volume size in GiB per data node.<br/>  opensearch.master\_user\_secret\_name: Name of the Secrets Manager secret holding the master user credentials.<br/>  k8s\_namespace: Kubernetes namespace for the data management components; DNS-1123 label of at most 63 characters that must not start with kube- or be default, nginx, traefik-ingress or amazon-cloudwatch.<br/>  pvc\_backup.enable: (optional) Back up the EBS volumes of PVCs using the storage class gp3-backup with AWS Backup; defaults to false.<br/>  pvc\_backup.retention\_days: (optional) Retention in days of the AWS Backup recovery points; defaults to 35.<br/>  pvc\_backup.schedule: (optional) AWS Backup schedule as cron expression in UTC; defaults to daily at 03:00.<br/>  pvc\_backup.start\_window\_minutes: (optional) Minutes after the scheduled time within which the AWS Backup job must start; defaults to 60. | <pre>object({<br/>    enable = optional(bool, true)<br/>    buckets = list(object({<br/>      create                             = bool<br/>      name                               = string<br/>      versioning                         = bool<br/>      logging                            = bool<br/>      noncurrent_version_expiration_days = optional(number)<br/>      backup = optional(object({<br/>        enable               = optional(bool, false)<br/>        retention_days       = optional(number, 35)<br/>        schedule             = optional(string, "cron(0 3 * * ? *)")<br/>        start_window_minutes = optional(number, 60)<br/>      }), {})<br/>    }))<br/>    opensearch = object({<br/>      enable                  = bool<br/>      domain_name             = string<br/>      engine_version          = string<br/>      instance_type           = string<br/>      instance_count          = number<br/>      volume_size             = number<br/>      master_user_secret_name = string<br/>    })<br/>    k8s_namespace = string<br/>    pvc_backup = optional(object({<br/>      enable               = optional(bool, false)<br/>      retention_days       = optional(number, 35)<br/>      schedule             = optional(string, "cron(0 3 * * ? *)")<br/>      start_window_minutes = optional(number, 60)<br/>    }), {})<br/>  })</pre> | <pre>{<br/>  "buckets": [<br/>    {<br/>      "create": true,<br/>      "logging": false,<br/>      "name": "raw-data-storage",<br/>      "versioning": false<br/>    },<br/>    {<br/>      "create": true,<br/>      "logging": false,<br/>      "name": "data-storage",<br/>      "versioning": false<br/>    }<br/>  ],<br/>  "enable": true,<br/>  "k8s_namespace": "datamanagement",<br/>  "opensearch": {<br/>    "domain_name": "data-management-domain",<br/>    "enable": false,<br/>    "engine_version": "OpenSearch_2.17",<br/>    "instance_count": 1,<br/>    "instance_type": "m7g.medium.search",<br/>    "master_user_secret_name": "opensearch-master-user",<br/>    "volume_size": 100<br/>  }<br/>}</pre> | no |
| <a name="input_database"></a> [database](#input\_database) | Configuration of the PostgreSQL RDS instance used by SIMPHERA.<br/>  db\_name: Name of the database created in the instance; letters, digits and underscores, starting with a letter, at most 63 characters.<br/>  postgresqlApplyImmediately: Apply modifications immediately instead of in the next maintenance window.<br/>  postgresqlStorage: Initial allocated storage in GiB.<br/>  postgresqlMaxStorage: Upper limit in GiB for storage autoscaling.<br/>  postgresqlVersion: PostgreSQL major version.<br/>  db\_instance\_type: RDS instance class, e.g. db.t4g.large.<br/>  enable\_deletion\_protection: Protect the instance against deletion.<br/>  multi\_az: Deploy a standby instance in a second availability zone.<br/>  secret\_name: Name of the Secrets Manager secret holding the database credentials.<br/>  cloudwatch\_retention: (optional) Retention in days of the database CloudWatch logs; defaults to the global cloudwatch\_retention.<br/>  backup.enable: (optional) Back up the instance with AWS Backup; defaults to false.<br/>  backup.retention\_days: (optional) Retention in days of the AWS Backup recovery points; defaults to 35.<br/>  backup.schedule: (optional) AWS Backup schedule as cron expression in UTC; defaults to daily at 03:00.<br/>  backup.start\_window\_minutes: (optional) Minutes after the scheduled time within which the AWS Backup job must start; defaults to 60.<br/>  backup.native\_retention\_days: (optional) Retention in days of the native RDS automated backups, 0 disables them; defaults to 1.<br/>  backup.native\_window: (optional) Daily UTC window for native RDS automated backups, e.g. 01:00-02:00; must not overlap with backup.schedule. Chosen by AWS if unset. | <pre>object({<br/>    db_name                    = string<br/>    postgresqlApplyImmediately = bool<br/>    postgresqlStorage          = number<br/>    postgresqlMaxStorage       = number<br/>    postgresqlVersion          = string<br/>    db_instance_type           = string<br/>    enable_deletion_protection = bool<br/>    multi_az                   = bool<br/>    secret_name                = string<br/>    cloudwatch_retention       = optional(number)<br/>    backup = optional(object({<br/>      enable                = optional(bool, false)<br/>      retention_days        = optional(number, 35)<br/>      schedule              = optional(string, "cron(0 3 * * ? *)")<br/>      start_window_minutes  = optional(number, 60)<br/>      native_retention_days = optional(number, 1)<br/>      native_window         = optional(string)<br/>    }), {})<br/>  })</pre> | <pre>{<br/>  "db_instance_type": "db.t4g.large",<br/>  "db_name": "simphera",<br/>  "enable_deletion_protection": false,<br/>  "multi_az": false,<br/>  "postgresqlApplyImmediately": true,<br/>  "postgresqlMaxStorage": 100,<br/>  "postgresqlStorage": 20,<br/>  "postgresqlVersion": "15",<br/>  "secret_name": "simphera-db-secret"<br/>}</pre> | no |
| <a name="input_efs_csi_config"></a> [efs\_csi\_config](#input\_efs\_csi\_config) | Configuration of the AWS EKS add-on efs csi.<br/>  enable: (optional) Deploy the add-on; defaults to true. | <pre>object({<br/>    enable = optional(bool, true)<br/>  })</pre> | <pre>{<br/>  "enable": true<br/>}</pre> | no |
| <a name="input_eks"></a> [eks](#input\_eks) | Configuration of the EKS cluster and its managed node groups.<br/>  kubernetes\_version: Kubernetes version of the cluster.<br/>  api\_subnet\_ids: (optional) Subnet ids for the cluster API endpoint; defaults to [].<br/>  map\_principals[].arn: ARN of the IAM principal granted cluster access.<br/>  map\_principals[].groups: Kubernetes groups assigned to the principal.<br/>  cloudwatch\_log\_group\_retention: (optional) Retention in days of the cluster log group.<br/>  node\_groups.<key>.node\_group\_name: Name of the node group; letters, digits, hyphens and underscores, starting with a letter or digit, at most 36 characters, unique across node\_groups and gpu\_node\_groups and without "gpu" in it.<br/>  node\_groups.<key>.instance\_types: Instance types, in order of preference.<br/>  node\_groups.<key>.capacity\_type: (optional) ON\_DEMAND or SPOT; defaults to ON\_DEMAND.<br/>  node\_groups.<key>.max\_size: Maximum number of nodes.<br/>  node\_groups.<key>.min\_size: Minimum number of nodes.<br/>  node\_groups.<key>.custom\_ami\_id: (optional) Custom AMI id; defaults to "" (EKS optimized AMI).<br/>  node\_groups.<key>.ami\_type: (optional) AMI type; defaults to AL2023\_x86\_64\_STANDARD.<br/>  node\_groups.<key>.block\_device\_name: (optional) Device name of the data volume; defaults to /dev/xvdb.<br/>  node\_groups.<key>.volume\_size: Size in GiB of the data volume.<br/>  node\_groups.<key>.k8s\_labels: (optional) Kubernetes labels of the nodes; keys follow the Kubernetes qualified name syntax with at most 82 characters, values have at most 63 characters; defaults to {}.<br/>  node\_groups.<key>.k8s\_taints: (optional) Kubernetes taints of the nodes; defaults to [].<br/>  node\_groups.<key>.k8s\_taints[].key: Taint key; Kubernetes qualified name.<br/>  node\_groups.<key>.k8s\_taints[].value: Taint value; at most 63 characters of letters, digits, hyphens, underscores and dots, may be empty.<br/>  node\_groups.<key>.k8s\_taints[].effect: Taint effect: NO\_SCHEDULE, PREFER\_NO\_SCHEDULE or NO\_EXECUTE.<br/>  enable\_gpu\_node\_groups: (optional) Create the GPU node groups; defaults to false.<br/>  gpu\_node\_groups.<key>.node\_group\_name: Name of the GPU node group; same rules as for node\_groups, but it must contain "gpu".<br/>  gpu\_node\_groups.<key>.instance\_types: GPU instance types, in order of preference.<br/>  gpu\_node\_groups.<key>.capacity\_type: (optional) ON\_DEMAND or SPOT; defaults to ON\_DEMAND.<br/>  gpu\_node\_groups.<key>.max\_size: Maximum number of nodes.<br/>  gpu\_node\_groups.<key>.min\_size: Minimum number of nodes.<br/>  gpu\_node\_groups.<key>.custom\_ami\_id: (optional) Custom AMI id; defaults to "".<br/>  gpu\_node\_groups.<key>.block\_device\_name: (optional) Device name of the data volume; defaults to /dev/sda1.<br/>  gpu\_node\_groups.<key>.volume\_size: Size in GiB of the data volume.<br/>  gpu\_node\_groups.<key>.driver\_version: (optional) NVIDIA driver version, two or three numbers separated by dots; defaults to 595.71.05.<br/>  gpu\_node\_groups.<key>.k8s\_labels: (optional) Kubernetes labels of the nodes; keys follow the Kubernetes qualified name syntax with at most 82 characters, values have at most 63 characters; defaults to {}.<br/>  gpu\_node\_groups.<key>.k8s\_taints: (optional) Kubernetes taints of the nodes.<br/>  gpu\_node\_groups.<key>.k8s\_taints[].key: Taint key; Kubernetes qualified name.<br/>  gpu\_node\_groups.<key>.k8s\_taints[].value: Taint value; at most 63 characters of letters, digits, hyphens, underscores and dots, may be empty.<br/>  gpu\_node\_groups.<key>.k8s\_taints[].effect: Taint effect: NO\_SCHEDULE, PREFER\_NO\_SCHEDULE or NO\_EXECUTE. | <pre>object({<br/>    kubernetes_version = string<br/>    api_subnet_ids     = optional(list(string), [])<br/>    map_principals = optional(list(object({<br/>      arn    = string<br/>      groups = list(string)<br/>    })), [])<br/>    cloudwatch_log_group_retention = optional(number)<br/>    node_groups = map(object({<br/>      node_group_name   = string<br/>      instance_types    = list(string)<br/>      capacity_type     = optional(string, "ON_DEMAND")<br/>      max_size          = number<br/>      min_size          = number<br/>      custom_ami_id     = optional(string, "")<br/>      ami_type          = optional(string, "AL2023_x86_64_STANDARD")<br/>      block_device_name = optional(string, "/dev/xvdb")<br/>      volume_size       = number<br/>      k8s_labels        = optional(map(string), {})<br/>      k8s_taints = optional(list(object({<br/>        key    = string<br/>        value  = string<br/>        effect = string<br/>      })), [])<br/>    }))<br/>    enable_gpu_node_groups = optional(bool, false)<br/>    gpu_node_groups = optional(map(object({<br/>      node_group_name   = string<br/>      instance_types    = list(string)<br/>      capacity_type     = optional(string, "ON_DEMAND")<br/>      max_size          = number<br/>      min_size          = number<br/>      custom_ami_id     = optional(string, "")<br/>      block_device_name = optional(string, "/dev/sda1")<br/>      volume_size       = number<br/>      driver_version    = optional(string, "595.71.05")<br/>      k8s_labels        = optional(map(string), {})<br/>      k8s_taints = optional(list(object({<br/>        key    = string<br/>        value  = string<br/>        effect = string<br/>      })))<br/>    })))<br/>  })</pre> | <pre>{<br/>  "enable_gpu_node_groups": false,<br/>  "gpu_node_groups": {<br/>    "gpuexecnodes": {<br/>      "block_device_name": "/dev/sda1",<br/>      "capacity_type": "ON_DEMAND",<br/>      "driver_version": "595.71.05",<br/>      "instance_types": [<br/>        "g5.2xlarge"<br/>      ],<br/>      "k8s_labels": {<br/>        "product": "data_management",<br/>        "purpose": "gpu"<br/>      },<br/>      "k8s_taints": [<br/>        {<br/>          "effect": "NO_SCHEDULE",<br/>          "key": "purpose",<br/>          "value": "gpu"<br/>        },<br/>        {<br/>          "effect": "NO_SCHEDULE",<br/>          "key": "nvidia.com/gpu",<br/>          "value": ""<br/>        }<br/>      ],<br/>      "max_size": 3,<br/>      "min_size": 1,<br/>      "node_group_name": "gpuexecnodes",<br/>      "volume_size": 200<br/>    }<br/>  },<br/>  "kubernetes_version": "1.35",<br/>  "node_groups": {<br/>    "default": {<br/>      "ami_type": "AL2023_x86_64_STANDARD",<br/>      "block_device_name": "/dev/xvdb",<br/>      "capacity_type": "ON_DEMAND",<br/>      "instance_types": [<br/>        "m6a.4xlarge",<br/>        "m5a.4xlarge",<br/>        "m5.4xlarge",<br/>        "m6i.4xlarge",<br/>        "m4.4xlarge",<br/>        "m7i.4xlarge",<br/>        "m7a.4xlarge"<br/>      ],<br/>      "k8s_labels": {<br/>        "product": "data_management"<br/>      },<br/>      "max_size": 3,<br/>      "min_size": 1,<br/>      "node_group_name": "default",<br/>      "volume_size": 200<br/>    },<br/>    "execnodes": {<br/>      "ami_type": "AL2023_x86_64_STANDARD",<br/>      "block_device_name": "/dev/xvdb",<br/>      "capacity_type": "ON_DEMAND",<br/>      "instance_types": [<br/>        "m6a.4xlarge",<br/>        "m5a.4xlarge",<br/>        "m5.4xlarge",<br/>        "m6i.4xlarge",<br/>        "m4.4xlarge",<br/>        "m7i.4xlarge",<br/>        "m7a.4xlarge"<br/>      ],<br/>      "k8s_labels": {<br/>        "product": "data_management",<br/>        "purpose": "execution"<br/>      },<br/>      "k8s_taints": [<br/>        {<br/>          "effect": "NO_SCHEDULE",<br/>          "key": "purpose",<br/>          "value": "execution"<br/>        }<br/>      ],<br/>      "max_size": 3,<br/>      "min_size": 1,<br/>      "node_group_name": "execnodes",<br/>      "volume_size": 200<br/>    }<br/>  }<br/>}</pre> | no |
| <a name="input_gpu_operator_config"></a> [gpu\_operator\_config](#input\_gpu\_operator\_config) | Configuration of the NVIDIA GPU operator deployed as helm release.<br/>  enable: (optional) Deploy the GPU operator; defaults to true.<br/>  helm\_repository: (optional) URL of the helm chart repository.<br/>  helm\_version: (optional) Version of the helm chart.<br/>  chart\_values: (optional) YAML string overriding the default values.yaml of the chart. | <pre>object({<br/>    enable          = optional(bool, true)<br/>    helm_repository = optional(string, "https://helm.ngc.nvidia.com/nvidia")<br/>    helm_version    = optional(string, "v26.3.2")<br/>    chart_values = optional(string, <<-YAML<br/><br/>    YAML<br/>    )<br/>  })</pre> | <pre>{<br/>  "enable": false<br/>}</pre> | no |
| <a name="input_infrastructure_name"></a> [infrastructure\_name](#input\_infrastructure\_name) | Name of the infrastructure, used as prefix of AWS and Kubernetes resource names. Lowercase letters, digits and single hyphens, starting with a letter, 1 to 27 characters. | `string` | `"simphera-infra"` | no |
| <a name="input_ingress_nginx_config"></a> [ingress\_nginx\_config](#input\_ingress\_nginx\_config) | Configuration of ingress-nginx deployed as helm release.<br/>  enable: Deploy ingress-nginx.<br/>  helm\_repository: (optional) URL of the helm chart repository.<br/>  helm\_version: (optional) Version of the helm chart.<br/>  chart\_values: (optional) YAML string overriding the default values.yaml of the chart. | <pre>object({<br/>    enable          = bool<br/>    helm_repository = optional(string, "https://kubernetes.github.io/ingress-nginx")<br/>    helm_version    = optional(string, "4.12.1")<br/>    chart_values = optional(string, <<-YAML<br/>      controller:<br/>        images:<br/>          registry: "registry.k8s.io"<br/>        service:<br/>          annotations:<br/>            service.beta.kubernetes.io/aws-load-balancer-scheme: internet-facing<br/>        allowSnippetAnnotations: true<br/>        config:<br/>          strict-validate-path-type: false<br/>          annotations-risk-level: Critical<br/>      YAML<br/>    )<br/>  })</pre> | <pre>{<br/>  "enable": false<br/>}</pre> | no |
| <a name="input_license_server"></a> [license\_server](#input\_license\_server) | Configuration of the license server EC2 instance.<br/>  enable: (optional) Deploy the license server; defaults to false.<br/>  instance\_type: (optional) EC2 instance type; defaults to t3a.large.<br/>  codemeter: (optional) Download URL of the CodeMeter runtime installed on the instance. | <pre>object({<br/>    enable        = optional(bool, false)<br/>    instance_type = optional(string, "t3a.large")<br/>    codemeter     = optional(string, "https://www.wibu.com/support/user/user-software/file/download/15803.html?tx_wibudownloads_downloadlist%5BdirectDownload%5D=directDownload&tx_wibudownloads_downloadlist%5BuseAwsS3%5D=0&cHash=8dba7ab094dec6267346f04fce2a2bcd")<br/>  })</pre> | <pre>{<br/>  "codemeter": "https://www.wibu.com/support/user/user-software/file/download/15803.html?tx_wibudownloads_downloadlist%5BdirectDownload%5D=directDownload&tx_wibudownloads_downloadlist%5BuseAwsS3%5D=0&cHash=8dba7ab094dec6267346f04fce2a2bcd",<br/>  "enable": true,<br/>  "instance_type": "t3a.large"<br/>}</pre> | no |
| <a name="input_patching"></a> [patching](#input\_patching) | Configuration of OS patching with AWS Systems Manager Patch Manager.<br/>  enable: (optional) Enable patching; defaults to false.<br/>  maintainance\_duration: (optional) Duration in hours of the maintenance window; defaults to 3.<br/>  scan\_schedule: (optional) Cron expression of the patch scan; defaults to cron(0 0 * * ? *).<br/>  install\_schedule: (optional) Cron expression of the patch installation; defaults to cron(0 3 * * ? *).<br/>  ssm\_logs\_retention: (optional) Retention in days of the SSM logs. | <pre>object({<br/>    enable                = optional(bool, false)<br/>    maintainance_duration = optional(number, 3)<br/>    scan_schedule         = optional(string, "cron(0 0 * * ? *)")<br/>    install_schedule      = optional(string, "cron(0 3 * * ? *)")<br/>    ssm_logs_retention    = optional(number)<br/>  })</pre> | <pre>{<br/>  "enable": false,<br/>  "install_schedule": "cron(0 3 * * ? *)",<br/>  "maintainance_duration": 3,<br/>  "scan_schedule": "cron(0 0 * * ? *)"<br/>}</pre> | no |
| <a name="input_s3_csi_config"></a> [s3\_csi\_config](#input\_s3\_csi\_config) | Configuration of the AWS EKS add-on aws-mountpoint-s3-csi-driver.<br/>  enable: (optional) Deploy the add-on; defaults to false.<br/>  configuration\_values: (optional) JSON/YAML add-on configuration following the add-on configuration schema. | <pre>object({<br/>    enable = optional(bool, false)<br/>    configuration_values = optional(string, <<-YAML<br/>      node:<br/>          tolerateAllTaints: true<br/>      YAML<br/>    )<br/>  })</pre> | <pre>{<br/>  "enable": false<br/>}</pre> | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to resources | `map(string)` | <pre>{<br/>  "PRODUCT": "SIMPHERA",<br/>  "managed_by": "terraform"<br/>}</pre> | no |
| <a name="input_traefik_config"></a> [traefik\_config](#input\_traefik\_config) | Configuration of the Traefik ingress controller, deployed in front of ingress-nginx when using chain mode.<br/>  enable: Deploy Traefik.<br/>  chain\_mode: (optional) Chain Traefik in front of ingress-nginx; defaults to false.<br/>  helm\_repository: (optional) URL of the helm chart repository.<br/>  helm\_version: (optional) Version of the helm chart.<br/>  chart\_values: (optional) YAML string overriding the default values.yaml of the chart. | <pre>object({<br/>    enable          = bool<br/>    chain_mode      = optional(bool, false)<br/>    helm_repository = optional(string, "https://helm.traefik.io/traefik")<br/>    helm_version    = optional(string, "40.2.0")<br/>    chart_values    = optional(string, "")<br/>  })</pre> | <pre>{<br/>  "enable": false<br/>}</pre> | no |
| <a name="input_vpc"></a> [vpc](#input\_vpc) | VPC configuration. Set id and the subnet ids to use an existing VPC, otherwise a new VPC is created.<br/>  id: (optional) Id of an existing VPC.<br/>  cidr\_block: CIDR block of the VPC.<br/>  private\_subnets\_cidrs: CIDR blocks of the private subnets, one per availability zone.<br/>  public\_subnets\_cidrs: CIDR blocks of the public subnets, one per availability zone.<br/>  private\_subnets\_ids: (optional) Ids of existing private subnets.<br/>  public\_subnets\_ids: (optional) Ids of existing public subnets.<br/>  flow\_logs\_retention: (optional) Retention in days of the VPC flow logs. | <pre>object({<br/>    id                    = optional(string)<br/>    cidr_block            = string<br/>    private_subnets_cidrs = list(string)<br/>    public_subnets_cidrs  = list(string)<br/>    private_subnets_ids   = optional(list(string))<br/>    public_subnets_ids    = optional(list(string))<br/>    flow_logs_retention   = optional(number)<br/>  })</pre> | <pre>{<br/>  "cidr_block": "10.1.0.0/18",<br/>  "private_subnets_cidrs": [<br/>    "10.1.0.0/22",<br/>    "10.1.4.0/22",<br/>    "10.1.8.0/22"<br/>  ],<br/>  "public_subnets_cidrs": [<br/>    "10.1.12.0/22",<br/>    "10.1.16.0/22",<br/>    "10.1.20.0/22"<br/>  ]<br/>}</pre> | no |
| <a name="input_vpc_cni_addon_configuration"></a> [vpc\_cni\_addon\_configuration](#input\_vpc\_cni\_addon\_configuration) | A YAML string of the configuration values to be applied to the AWS VPC CNI addon. For a list of valid configuration values run `aws eks describe-addon-configuration` for the vpc-cni, as described here: https://docs.aws.amazon.com/cli/latest/reference/eks/describe-addon-versions.html) | `string` | `"enableNetworkPolicy: \"true\"\n"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_account_id"></a> [account\_id](#output\_account\_id) | The AWS account id used for creating resources. |
| <a name="output_backup_vault"></a> [backup\_vault](#output\_backup\_vault) | Name of the AWS Backup vault managed by terraform, null if no backup is enabled. |
| <a name="output_data_management_buckets_service_account"></a> [data\_management\_buckets\_service\_account](#output\_data\_management\_buckets\_service\_account) | K8s service account name with access to the data management buckets |
| <a name="output_database_endpoint"></a> [database\_endpoint](#output\_database\_endpoint) | Endpoint of the shareddatabase |
| <a name="output_database_identifiers"></a> [database\_identifiers](#output\_database\_identifiers) | Identifiers of the databases from all instances. |
| <a name="output_eks_cluster_id"></a> [eks\_cluster\_id](#output\_eks\_cluster\_id) | Amazon EKS Cluster Name |
| <a name="output_managed_buckets"></a> [managed\_buckets](#output\_managed\_buckets) | S3 buckets managed by terraform. |
| <a name="output_opensearch_domain_endpoint"></a> [opensearch\_domain\_endpoint](#output\_opensearch\_domain\_endpoint) | OpenSearch Domain endpoint of data management |
<!-- END_TF_DOCS -->