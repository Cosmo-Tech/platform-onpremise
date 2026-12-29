#!/bin/sh
set -eu

: "${AZURE_TENANT_ID:?Missing AZURE_TENANT_ID}"
: "${AZURE_SUBSCRIPTION_ID:?Missing AZURE_SUBSCRIPTION_ID}"

export AZURE_CONFIG_DIR="${DNS_CACHE_DIR:-/tmp}/azure"
mkdir -p "$AZURE_CONFIG_DIR"

AUTH_MODE_FILE="${AZURE_CONFIG_DIR}/.auth_mode"

EXISTING_CLIENT_ID=$(get_kube_secret_key "AZURE_CLIENT_ID")
EXISTING_SECRET=$(get_kube_secret_key "AZURE_CLIENT_SECRET")

azure_auth_mode=""

# 1. Reuse Service Principal from Kubernetes secret if already provisioned
if [ -n "$EXISTING_CLIENT_ID" ] && [ -n "$EXISTING_SECRET" ]; then
    log "Found existing credentials in secret '${KUBE_SECRET_NAME}', authenticating via Service Principal..."
    if az login --service-principal \
        -u "$EXISTING_CLIENT_ID" \
        -p "$EXISTING_SECRET" \
        --tenant "$AZURE_TENANT_ID" >/dev/null 2>&1; then
        azure_auth_mode="sp"
    else
        log "Stored Service Principal credentials expired or invalid, falling back to interactive login..."
    fi
fi

# 2. Reuse cached CLI session if valid
if [ -z "$azure_auth_mode" ] && az account show >/dev/null 2>&1; then
    log "Reusing cached Azure CLI session..."
    azure_auth_mode="admin"
fi

# 3. First-time bootstrap via Device Code
if [ -z "$azure_auth_mode" ]; then
    log "No active Azure session found. Starting Device Code authentication..."
    az login --tenant "$AZURE_TENANT_ID" --use-device-code >/dev/null
    azure_auth_mode="admin"
fi

az account set --subscription "$AZURE_SUBSCRIPTION_ID"
printf '%s\n' "$azure_auth_mode" > "$AUTH_MODE_FILE"
log "Authenticated to Azure subscription ${AZURE_SUBSCRIPTION_ID} (mode:${azure_auth_mode})."

exit 0
