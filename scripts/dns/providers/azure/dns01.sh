#!/bin/sh
set -eu

: "${AZURE_ADMIN_CLIENT_ID:?Missing AZURE_ADMIN_CLIENT_ID}"
: "${AZURE_ADMIN_CLIENT_SECRET:?Missing AZURE_ADMIN_CLIENT_SECRET}"
: "${AZURE_TENANT_ID:?Missing AZURE_TENANT_ID}"
: "${AZURE_SUBSCRIPTION_ID:?Missing AZURE_SUBSCRIPTION_ID}"
: "${AZURE_DNS_ZONE_RG:?Missing AZURE_DNS_ZONE_RG}"

if ! az account show >/dev/null 2>&1; then
    log "Authenticating to Azure..."
    az login --service-principal \
        -u "$AZURE_ADMIN_CLIENT_ID" \
        -p "$AZURE_ADMIN_CLIENT_SECRET" \
        --tenant "$AZURE_TENANT_ID" >/dev/null
fi
az account set --subscription "$AZURE_SUBSCRIPTION_ID"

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

EXISTING_CLIENT_ID=$(get_kube_secret_key "client-id")
EXISTING_SECRET=$(get_kube_secret_key "client-secret")

if [ -z "$EXISTING_SECRET" ] || [ "$EXISTING_CLIENT_ID" != "$APP_ID" ]; then
    log "Resetting client secret for ${SP_DISPLAY_NAME}..."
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
