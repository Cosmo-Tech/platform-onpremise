#!/bin/sh
set -eu

: "${AZURE_ADMIN_CLIENT_ID:?Missing AZURE_ADMIN_CLIENT_ID}"
: "${AZURE_ADMIN_CLIENT_SECRET:?Missing AZURE_ADMIN_CLIENT_SECRET}"
: "${AZURE_TENANT_ID:?Missing AZURE_TENANT_ID}"
: "${AZURE_SUBSCRIPTION_ID:?Missing AZURE_SUBSCRIPTION_ID}"
: "${AZURE_DNS_ZONE_RG:?Missing AZURE_DNS_ZONE_RG}"
: "${CLUSTER_NAME:?Missing CLUSTER_NAME}"
: "${CLUSTER_DOMAIN:?Missing CLUSTER_DOMAIN}"
: "${CLUSTER_IP:?Missing CLUSTER_IP}"

printf '[dns-records] Authenticating to Azure...\n'
az login --service-principal \
    -u "$AZURE_ADMIN_CLIENT_ID" \
    -p "$AZURE_ADMIN_CLIENT_SECRET" \
    --tenant "$AZURE_TENANT_ID" >/dev/null
az account set --subscription "$AZURE_SUBSCRIPTION_ID"

printf '[dns-records] Converging Azure DNS A records (%s & *.%s in %s -> %s)...\n' \
    "$CLUSTER_NAME" "$CLUSTER_NAME" "$CLUSTER_DOMAIN" "$CLUSTER_IP"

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

printf '[dns-records] Azure DNS A records converged.\n'
exit 0
