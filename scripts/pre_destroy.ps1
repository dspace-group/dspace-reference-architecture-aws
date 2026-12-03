<#
.SYNOPSIS
    Deletes the resources that hold data or that Terraform cannot delete, so that "terraform destroy" can remove the rest.
.DESCRIPTION
    Reads the deployed resources from the Terraform state ("terraform show -json") and deletes them directly,
    because data can be written to them again while "terraform destroy" is running (S3 objects, recovery points):
        1. Kubernetes: scales down workloads, deletes LoadBalancer services, ingresses and PVCs
           (their AWS load balancers, ENIs and EBS volumes are not known to Terraform).
        2. Deletes the RDS DB instances. The final snapshot "<id>-final-snapshot" is created if Terraform is configured to do so,
           a colliding snapshot is removed after confirmation.
        3. Terminates the EC2 instances (license server).
        4. Empties and deletes all S3 buckets including object versions and delete markers.
        5. Deletes the AWS Backup vaults including all recovery points.
    The deleted resources are removed from the Terraform state by the refresh of "terraform destroy".
    Without -Execute nothing is changed (dry run).
.PARAMETER Execute
    Perform the changes. Without it the script only prints what it would do.
.PARAMETER Profile
    AWS CLI profile.
.PARAMETER Region
    AWS region. Defaults to the region of the AWS CLI configuration.
.PARAMETER KubeConfig
    Path to the kubeconfig of the EKS cluster. Defaults to the current kubectl context.
.PARAMETER SkipKubernetes
    Skip the Kubernetes cleanup.
.PARAMETER SkipS3
    Skip deleting S3 buckets.
.EXAMPLE
    ./scripts/pre_destroy.ps1 -Profile myprofile
    ./scripts/pre_destroy.ps1 -Profile myprofile -Execute
    terraform destroy
#>
[CmdletBinding()]
param(
    [switch]$Execute,
    [string]$Profile,
    [string]$Region,
    [string]$KubeConfig,
    [switch]$SkipKubernetes,
    [switch]$SkipS3
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path $PSScriptRoot -Parent

$awsArgs = @()
if ($Profile) { $awsArgs += @("--profile", $Profile) }
if ($Region) { $awsArgs += @("--region", $Region) }

function Write-Step($msg) { Write-Host "`n== $msg" -ForegroundColor Cyan }
function Write-Plan($msg) {
    if ($Execute) { Write-Host "  $msg" } else { Write-Host "  [dry-run] $msg" -ForegroundColor Yellow }
}

function Invoke-Aws {
    $out = & aws @awsArgs @args
    if ($LASTEXITCODE -ne 0) { throw "aws $($args -join ' ') failed" }
    return $out
}

function Invoke-AwsJson {
    $out = Invoke-Aws @args
    if (-not $out) { return $null }
    return ($out | Out-String | ConvertFrom-Json)
}

function Get-StateResources {
    Push-Location $repoRoot
    try {
        $json = terraform show -json
        if ($LASTEXITCODE -ne 0) { throw "terraform show failed" }
    }
    finally { Pop-Location }
    $state = $json | Out-String | ConvertFrom-Json
    $result = [System.Collections.Generic.List[object]]::new()
    function Walk($module, $acc) {
        if ($module.resources) { $acc.AddRange([object[]]$module.resources) }
        foreach ($child in $module.child_modules) { Walk $child $acc }
    }
    if ($state.values) { Walk $state.values.root_module $result }
    return $result.ToArray()
}

function Clear-S3Bucket([string]$bucket) {
    foreach ($kind in @("Versions", "DeleteMarkers")) {
        while ($true) {
            $query = "{Objects: $kind[].{Key:Key,VersionId:VersionId}}"
            $batch = Invoke-AwsJson s3api list-object-versions --bucket $bucket --max-items 1000 --query $query
            if (-not $batch -or -not $batch.Objects) { break }
            $tmp = New-TemporaryFile
            try {
                @{ Objects = $batch.Objects; Quiet = $true } | ConvertTo-Json -Depth 5 -Compress | Set-Content $tmp -Encoding ascii
                Invoke-Aws s3api delete-objects --bucket $bucket --delete "file://$($tmp.FullName)" | Out-Null
            }
            finally { Remove-Item $tmp -Force }
        }
    }

    # Incomplete multipart uploads also prevent the deletion of a bucket.
    while ($true) {
        $uploads = Invoke-AwsJson s3api list-multipart-uploads --bucket $bucket --max-items 1000 --query "Uploads[].{Key:Key,UploadId:UploadId}"
        if (-not $uploads) { break }
        foreach ($u in $uploads) {
            Invoke-Aws s3api abort-multipart-upload --bucket $bucket --key $u.Key --upload-id $u.UploadId | Out-Null
        }
    }
}

function Remove-S3Bucket([string]$bucket) {
    Write-Plan "delete bucket s3://$bucket (objects, versions, delete markers)"
    if (-not $Execute) { return }
    & aws @awsArgs s3api head-bucket --bucket $bucket 2>$null
    if ($LASTEXITCODE -ne 0) { Write-Host "  bucket $bucket not found, skipping"; return }

    # New objects, e.g. access logs, can arrive between emptying and deleting the bucket.
    foreach ($attempt in 1..5) {
        Clear-S3Bucket $bucket
        try { Invoke-Aws s3api delete-bucket --bucket $bucket | Out-Null; return }
        catch { Write-Host "  bucket $bucket not deleted (attempt $attempt of 5)" }
    }
    Write-Warning "Bucket $bucket still exists, terraform destroy may fail on it."
}

function Clear-BackupVault([string]$vault) {
    $points = @((Invoke-AwsJson backup list-recovery-points-by-backup-vault --backup-vault-name $vault).RecoveryPoints)
    foreach ($p in $points | Where-Object { $_.Status -ne "DELETING" }) {
        Invoke-Aws backup delete-recovery-point --backup-vault-name $vault --recovery-point-arn $p.RecoveryPointArn | Out-Null
    }

    if ($points.Count) { Write-Host "  waiting up to 10 minutes for the recovery points to be deleted" }
    $deadline = (Get-Date).AddMinutes(10)
    while ($points.Count -and (Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 15
        $points = @((Invoke-AwsJson backup list-recovery-points-by-backup-vault --backup-vault-name $vault).RecoveryPoints)
    }
}

function Remove-BackupVault([string]$vault) {
    & aws @awsArgs backup describe-backup-vault --backup-vault-name $vault 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "  vault $vault not found, skipping"; return }

    $count = @((Invoke-AwsJson backup list-recovery-points-by-backup-vault --backup-vault-name $vault).RecoveryPoints).Count
    Write-Plan "delete vault $vault including $count recovery points"
    if (-not $Execute) { return }

    # Running backup jobs can still add recovery points while the vault is emptied.
    foreach ($attempt in 1..3) {
        Clear-BackupVault $vault
        try { Invoke-Aws backup delete-backup-vault --backup-vault-name $vault | Out-Null; return }
        catch { Write-Host "  vault $vault not deleted (attempt $attempt of 3)" }
    }
    Write-Warning "Vault $vault still exists, terraform destroy may fail on it."
}

# Returns the identifier if the deletion is in progress, so that the caller can wait for it.
function Remove-DbInstance($db) {
    $id = $db.values.identifier
    $json = & aws @awsArgs rds describe-db-instances --db-instance-identifier $id 2>$null
    if ($LASTEXITCODE -ne 0) { Write-Host "  DB instance $id not found, skipping"; return }
    $info = ($json | Out-String | ConvertFrom-Json).DBInstances[0]
    if ($info.DBInstanceStatus -eq "deleting") { Write-Host "  DB instance $id is already being deleted"; return $id }

    $snapshotId = $db.values.final_snapshot_identifier
    $finalSnapshot = $snapshotId -and -not $db.values.skip_final_snapshot
    $snapshotInfo = if ($finalSnapshot) { "with final snapshot $snapshotId" } else { "without final snapshot" }
    Write-Plan "delete DB instance $id $snapshotInfo"
    if ($finalSnapshot) {
        & aws @awsArgs rds describe-db-snapshots --db-snapshot-identifier $snapshotId 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Plan "delete existing snapshot $snapshotId (the final snapshot would fail with SnapshotAlreadyExists)"
            if ($Execute) {
                $answer = Read-Host "  Delete snapshot $snapshotId permanently? [y/N]"
                if ($answer -ne "y") { Write-Warning "DB instance $id not deleted."; return }
                Invoke-Aws rds delete-db-snapshot --db-snapshot-identifier $snapshotId | Out-Null
            }
        }
    }
    if (-not $Execute) { return }

    if ($info.DeletionProtection) {
        Invoke-Aws rds modify-db-instance --db-instance-identifier $id --no-deletion-protection --apply-immediately | Out-Null
        Invoke-Aws rds wait db-instance-available --db-instance-identifier $id | Out-Null
    }
    $snapshotArgs = if ($finalSnapshot) { @("--final-db-snapshot-identifier", $snapshotId) } else { @("--skip-final-snapshot") }
    Invoke-Aws rds delete-db-instance --db-instance-identifier $id @snapshotArgs | Out-Null
    return $id
}

# Returns the identifier if the termination is in progress, so that the caller can wait for it.
function Remove-Ec2Instance([string]$id) {
    Write-Plan "terminate EC2 instance $id"
    if (-not $Execute) { return }
    $state = & aws @awsArgs ec2 describe-instances --instance-ids $id --query "Reservations[0].Instances[0].State.Name" --output text 2>$null
    if ($LASTEXITCODE -ne 0 -or $state -eq "terminated") { Write-Host "  instance $id not found, skipping"; return }
    if ($state -ne "shutting-down") {
        Invoke-Aws ec2 modify-instance-attribute --instance-id $id --no-disable-api-termination | Out-Null
        Invoke-Aws ec2 terminate-instances --instance-ids $id | Out-Null
    }
    return $id
}

function Invoke-KubernetesCleanup {
    Write-Step "Kubernetes: release load balancers and volumes"
    if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
        Write-Warning "kubectl not found, skipping Kubernetes cleanup"
        return
    }
    $kube = @()
    if ($KubeConfig) { $kube += @("--kubeconfig", $KubeConfig) }

    & kubectl @kube get ns 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Cluster not reachable, skipping Kubernetes cleanup. Orphaned load balancers/ENIs/EBS volumes may block VPC deletion."
        return
    }

    # kube-system hosts the load balancer controller, which must stay alive to remove the load balancers.
    Write-Plan "scale down Deployments/StatefulSets outside kube-system (releases PVCs)"
    $namespaces = (& kubectl @kube get ns -o jsonpath="{.items[*].metadata.name}") -split " " | Where-Object { $_ -ne "kube-system" }
    if ($Execute) {
        foreach ($ns in $namespaces) {
            & kubectl @kube scale deployment, statefulset --all --replicas=0 -n $ns 2>$null | Out-Null
        }
    }

    $services = (& kubectl @kube get svc -A -o json | ConvertFrom-Json).items | Where-Object { $_.spec.type -eq "LoadBalancer" }
    foreach ($s in $services) {
        Write-Plan "delete LoadBalancer service $($s.metadata.namespace)/$($s.metadata.name)"
        if ($Execute) { & kubectl @kube delete svc $s.metadata.name -n $s.metadata.namespace --wait=false | Out-Null }
    }

    Write-Plan "delete all Ingresses and PersistentVolumeClaims"
    if ($Execute) {
        & kubectl @kube delete ingress --all -A --wait=false 2>$null | Out-Null
        & kubectl @kube delete pvc --all -A --wait=false | Out-Null
    }

    if ($Execute) {
        Write-Host "  waiting up to 10 minutes for load balancers and PVs to be released"
        $deadline = (Get-Date).AddMinutes(10)
        do {
            $lb = @((& kubectl @kube get svc -A -o json | ConvertFrom-Json).items | Where-Object { $_.spec.type -eq "LoadBalancer" })
            $pv = @((& kubectl @kube get pv -o json | ConvertFrom-Json).items)
            if ($lb.Count -eq 0 -and $pv.Count -eq 0) { break }
            Start-Sleep -Seconds 15
        } while ((Get-Date) -lt $deadline)
        if ($lb.Count -or $pv.Count) {
            Write-Warning "Still present: $($lb.Count) LoadBalancer services, $($pv.Count) PersistentVolumes (retained PVs must be deleted manually)."
        }
    }
}

function Invoke-PreDestroy {
    Write-Step "Reading Terraform state"
    $resources = Get-StateResources
    $of = { param($type) @($resources | Where-Object { $_.type -eq $type }) }

    $dbs = & $of "aws_db_instance"
    $instances = & $of "aws_instance"
    $buckets = & $of "aws_s3_bucket"
    $vaults = & $of "aws_backup_vault"
    $clusters = & $of "aws_eks_cluster"

    if (-not $SkipKubernetes -and $clusters.Count -gt 0) { Invoke-KubernetesCleanup }

    Write-Step "RDS DB instances"
    $deletingDbs = @(foreach ($db in $dbs) { Remove-DbInstance $db })

    Write-Step "EC2 instances"
    $terminating = @(foreach ($i in $instances) { Remove-Ec2Instance $i.values.id })

    if (-not $SkipS3) {
        Write-Step "S3 buckets"
        foreach ($b in $buckets) { Remove-S3Bucket $b.values.bucket }
    }

    Write-Step "AWS Backup vaults"
    foreach ($v in $vaults) { Remove-BackupVault $v.values.name }

    if ($deletingDbs.Count -or $terminating.Count) {
        Write-Step "Waiting for the RDS and EC2 instances to be deleted"
        foreach ($id in $deletingDbs) { Invoke-Aws rds wait db-instance-deleted --db-instance-identifier $id | Out-Null }
        if ($terminating.Count) { Invoke-Aws ec2 wait instance-terminated --instance-ids @terminating | Out-Null }
    }
}

if (-not (Get-Command aws -ErrorAction SilentlyContinue)) { throw "AWS CLI not found." }
if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) { throw "terraform not found." }
if (-not $Execute) { Write-Host "Dry run: no changes will be made. Use -Execute to apply." -ForegroundColor Yellow }

Invoke-PreDestroy
