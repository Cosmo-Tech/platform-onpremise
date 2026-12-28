locals {
  local_path_base_dir = "/opt/local-path-provisioner"
}

data "kubernetes_nodes" "available" {}
