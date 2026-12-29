#!/bin/sh
set -eu

apply_kube_secret \
    --from-literal=provider="manual" \
    --from-literal=domain-zone="$CLUSTER_DOMAIN" \
    --from-literal=cluster-ip="$CLUSTER_IP"

log "Kubernetes secret '${KUBE_SECRET_NAME}' converged for manual DNS01."

exit 0
