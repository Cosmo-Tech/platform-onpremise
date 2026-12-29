resource "kubernetes_manifest" "longhorn_volume" {
  count = var.cloud_provider == "kob" && var.persistence_type == "longhorn" ? 1 : 0

  manifest = {
    apiVersion = "longhorn.io/v1beta2"
    kind       = "Volume"
    metadata = {
      name      = "${local.volume_name}"
      namespace = "longhorn-system"
      annotations = {
        "longhorn.io/resource-name" = "${var.main_name}"
      }
    }
    spec = {
      size             = tostring(var.size * 1024 * 1024 * 1024)
      numberOfReplicas = 1
      accessMode       = "rwo"
      dataLocality     = "disabled"
      frontend         = "blockdev"
      fromBackup       = ""
    }
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      manifest,
    ]
  }

  depends_on = [
    var.namespace,
  ]
}
