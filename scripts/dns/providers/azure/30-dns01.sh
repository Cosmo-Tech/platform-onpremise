#!/bin/sh
set -eu

: "${AZURE_TENANT_ID:?Missing AZURE_TENANT_ID}"
: "${AZURE_SUBSCRIPTION_ID:?Missing AZURE_SUBSCRIPTION_ID}"
: "${AZURE_DNS_ZONE_RG:?Missing AZURE_DNS_ZONE_RG}"

export AZURE_CONFIG_DIR="${DNS_CACHE_DIR:-/tmp}/azure"
AUTH_MODE_FILE="${AZURE_CONFIG_DIR}/.auth_mode"

azure_auth_mode=""
if [ -f "$AUTH_MODE_FILE" ]; then
    azure_auth_mode=$(cat "$AUTH_MODE_FILE")
fi

EXISTING_CLIENT_ID=$(get_kube_secret_key "client-id")
EXISTING_SECRET=$(get_kube_secret_key "client-secret")

if [ "$azure_auth_mode" = "sp" ] && [ -n "$EXISTING_CLIENT_ID" ] && [ -n "$EXISTING_SECRET" ]; then
    log "DNS01 Service Principal already active. Ensuring Kubernetes secret metadata..."
    apply_kube_secret \
        --from-literal=provider="azure" \
        --from-literal=client-id="$EXISTING_CLIENT_ID" \
        --from-literal=client-secret="$EXISTING_SECRET" \
        --from-literal=domain-zone="$CLUSTER_DOMAIN" \
        --from-literal=domain-zone-rg="$AZURE_DNS_ZONE_RG" \
        --from-literal=subscription-id="$AZURE_SUBSCRIPTION_ID" \
        --from-literal=tenant-id="$AZURE_TENANT_ID"

    exit 0
fi

log "Converging Azure AD App Registration & DNS01 role..."
SP_DISPLAY_NAME="${CLUSTER_NAME}-dns-challenge"

APP_ID=$(az ad app list --filter "displayName eq '${SP_DISPLAY_NAME}'" --query "[0].appId" -o tsv)
if [ -z "$APP_ID" ]; then
    APP_ID=$(az ad app create --display-name "$SP_DISPLAY_NAME" --sign-in-audience AzureADMyOrg --query appId -o tsv)
fi

SP_OBJECT_ID=$(az ad sp list --filter "appId eq '${APP_ID}'" --query "[0].id" -o tsv)
if [ -z "$SP_OBJECT_ID" ]; then
    SP_OBJECT_ID=$(az ad sp create --id "$APP_ID" --query id -o tsv)
fi

ZONE_ID=$(az network dns zone show --resource-group "$AZURE_DNS_ZONE_RG" --name "$CLUSTER_DOMAIN" --query id -o tsv)
EXISTING_ROLE=$(az role assignment list --assignee "$SP_OBJECT_ID" --role "DNS Zone Contributor" --scope "$ZONE_ID" --query "[0].id" -o tsv)
if [ -z "$EXISTING_ROLE" ]; then
    az role assignment create \
        --assignee-object-id "$SP_OBJECT_ID" \
        --assignee-principal-type ServicePrincipal \
        --role "DNS Zone Contributor" \
        --scope "$ZONE_ID" >/dev/null
fi

if [ -z "$EXISTING_SECRET" ] || [ "$EXISTING_CLIENT_ID" != "$APP_ID" ]; then
    log "Generating client secret for ${SP_DISPLAY_NAME}..."
    CLIENT_SECRET=$(az ad app credential reset --id "$APP_ID" --display-name "$SP_DISPLAY_NAME" --years 2 --query password -o tsv)
else
    log "Reusing existing client secret from Kubernetes."
    CLIENT_SECRET="$EXISTING_SECRET"
fi

apply_kube_secret \
    --from-literal=provider="azure" \
    --from-literal=client-id="$APP_ID" \
    --from-literal=client-secret="$CLIENT_SECRET" \
    --from-literal=domain-zone="$CLUSTER_DOMAIN" \
    --from-literal=domain-zone-rg="$AZURE_DNS_ZONE_RG" \
    --from-literal=subscription-id="$AZURE_SUBSCRIPTION_ID" \
    --from-literal=tenant-id="$AZURE_TENANT_ID"

log "Azure DNS01 bootstrap completed."

exit 0
