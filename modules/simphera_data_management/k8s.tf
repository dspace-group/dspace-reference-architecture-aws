resource "kubernetes_namespace_v1" "data_management" {
  metadata {
    name = var.k8s_namespace
  }
}

resource "kubernetes_storage_class_v1" "gp3_backup" {
  metadata {
    name = "gp3-backup"
  }
  storage_provisioner = "ebs.csi.aws.com"
  volume_binding_mode = "WaitForFirstConsumer"
  parameters = {
    type                        = "gp3"
    "csi.storage.k8s.io/fstype" = "ext4"
    tagSpecification_1          = "${var.pvc_backup_tag.key}=${var.pvc_backup_tag.value}"
  }
}
