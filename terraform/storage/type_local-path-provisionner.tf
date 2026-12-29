locals {
  local_path_base_dir = "/opt/k3s/local-path-provisioner"
}

data "kubernetes_nodes" "available" {}
