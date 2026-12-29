locals {
  # Volumes are renamed with md5 to avoid Longhorn char limits (~40 chars).
  # Longhorn is automatically renaming volumes with automatics ID when this limit is reached.
  # MD5 size is always 32 char.
  # An annotation "longhorn.io/resource-name" is added to allow better lisibility.
  volume_name = "vol-${md5(var.main_name)}"
  pv_name     = "pv-${var.main_name}"
  pvc_name    = var.pvc_name
}


resource "kubernetes_persistent_volume" "pv" {
  count = var.cloud_provider == "kob" ? 1 : 0

  metadata {
    name = local.pv_name
    labels = var.persistence_type == "local-path-provisionner" ? {
      "local-path/resource-name" = var.main_name
    } : null
  }

  spec {
    persistent_volume_reclaim_policy = "Retain"
    capacity = {
      storage = "${var.size}Gi"
    }
    access_modes       = ["ReadWriteOnce"]
    storage_class_name = var.storage_class_name

    claim_ref {
      namespace = var.namespace
      name      = local.pvc_name
    }

    dynamic "persistent_volume_source" {
      for_each = var.persistence_type == "longhorn" ? [1] : []
      content {
        csi {
          driver        = "driver.longhorn.io"
          fs_type       = "ext4"
          volume_handle = local.volume_name
          volume_attributes = {
            numberOfReplicas    = "1"
            staleReplicaTimeout = "30"
            dataLocality        = "disabled"
          }
        }
      }
    }

    dynamic "persistent_volume_source" {
      for_each = var.persistence_type == "local-path-provisionner" ? [1] : []
      content {
        local {
          path = "${local.local_path_base_dir}/${local.pv_name}_${var.namespace}_${local.pvc_name}"
        }
      }
    }

    dynamic "node_affinity" {
      for_each = var.persistence_type == "local-path-provisionner" ? [1] : []
      content {
        required {
          node_selector_term {
            match_expressions {
              key      = "kubernetes.io/os"
              operator = "In"
              values   = ["linux"]
            }
          }
        }
      }
    }
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      metadata[0],
      spec[0],
    ]
  }

  depends_on = [
    kubernetes_manifest.longhorn_volume,
  ]
}


resource "kubernetes_persistent_volume_claim" "pvc" {
  count = var.cloud_provider == "kob" && var.create_pvc ? 1 : 0

  metadata {
    namespace = var.namespace
    name      = local.pvc_name
  }

  spec {
    access_modes       = kubernetes_persistent_volume.pv[0].spec[0].access_modes
    storage_class_name = kubernetes_persistent_volume.pv[0].spec[0].storage_class_name
    volume_name        = kubernetes_persistent_volume.pv[0].metadata[0].name

    resources {
      requests = {
        storage = kubernetes_persistent_volume.pv[0].spec[0].capacity.storage
      }
    }
  }

  lifecycle {
    replace_triggered_by = [
      terraform_data.pv_pvc_binding_check.output
    ]
  }

  depends_on = [
    kubernetes_persistent_volume.pv[0],
  ]
}

resource "terraform_data" "pv_pvc_binding_check" {
  input = md5("${var.namespace}-${local.pv_name}-${local.pvc_name}")
}
