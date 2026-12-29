#!/bin/sh
set -eu

: "${AZURE_DNS_ZONE_RG:?Missing AZURE_DNS_ZONE_RG}"

export AZURE_CONFIG_DIR="${DNS_CACHE_DIR:-/tmp}/azure"

log "Converging Azure DNS A records (${CLUSTER_NAME} & *.${CLUSTER_NAME} in ${CLUSTER_DOMAIN} -> ${CLUSTER_IP})..."

for rec in "$CLUSTER_NAME" "*.${CLUSTER_NAME}"; do
    az network dns record-set a create \
        --resource-group "$AZURE_DNS_ZONE_RG" \
        --zone-name "$CLUSTER_DOMAIN" \
        --name "$rec" \
        --ttl 300 >/dev/null

    az network dns record-set a update \
        --resource-group "$AZURE_DNS_ZONE_RG" \
        --zone-name "$CLUSTER_DOMAIN" \
        --name "$rec" \
        --set aRecords="[{\"ipv4Address\":\"${CLUSTER_IP}\"}]" >/dev/null
done

log "Azure DNS A records converged."

exit 0
