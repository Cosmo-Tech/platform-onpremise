#!/bin/sh
set -eu

: "${AWS_DEFAULT_REGION:?Missing AWS_DEFAULT_REGION}"
export AWS_DEFAULT_REGION

AWS_CACHE="${DNS_CACHE_DIR:-/tmp}/aws"
mkdir -p "$AWS_CACHE"
export AWS_CONFIG_FILE="${AWS_CACHE}/config"
export AWS_SHARED_CREDENTIALS_FILE="${AWS_CACHE}/credentials"
AUTH_MODE_FILE="${AWS_CACHE}/.auth_mode"

EXISTING_AK=$(get_kube_secret_key "AWS_ACCESS_KEY_ID")
EXISTING_SK=$(get_kube_secret_key "AWS_SECRET_ACCESS_KEY")

aws_auth_mode=""

# 1. Reuse IAM credentials from Kubernetes secret if already provisioned
if [ -n "$EXISTING_AK" ] && [ -n "$EXISTING_SK" ]; then
    if AWS_ACCESS_KEY_ID="$EXISTING_AK" AWS_SECRET_ACCESS_KEY="$EXISTING_SK" aws sts get-caller-identity >/dev/null 2>&1; then
        aws_auth_mode="iam_dns"
        umask_old=$(umask)
        umask 077
        cat > "$AWS_SHARED_CREDENTIALS_FILE" <<EOF
[default]
aws_access_key_id = ${EXISTING_AK}
aws_secret_access_key = ${EXISTING_SK}
EOF
        umask "$umask_old"
        log "Authenticated to AWS using existing credentials from secret '${KUBE_SECRET_NAME}'."
    fi
fi

# 2. Reuse cached CLI session if valid
if [ -z "$aws_auth_mode" ] && aws sts get-caller-identity >/dev/null 2>&1; then
    aws_auth_mode="admin"
    log "Reusing cached AWS CLI session..."
fi

# 3. First-time bootstrap via browser/device-code flow
if [ -z "$aws_auth_mode" ]; then
    log "No active AWS session found. Starting interactive browser/device-code authentication..."
    if [ -n "${AWS_SSO_START_URL:-}" ] && [ -n "${AWS_SSO_REGION:-}" ]; then
        cat > "$AWS_CONFIG_FILE" <<EOF
[default]
sso_start_url = ${AWS_SSO_START_URL}
sso_region = ${AWS_SSO_REGION}
sso_account_id = ${AWS_SSO_ACCOUNT_ID:?Missing AWS_SSO_ACCOUNT_ID}
sso_role_name = ${AWS_SSO_ROLE_NAME:?Missing AWS_SSO_ROLE_NAME}
region = ${AWS_DEFAULT_REGION}
EOF
        aws sso login --use-device-code
    else
        aws login --remote
    fi
    aws_auth_mode="admin"
fi

printf '%s\n' "$aws_auth_mode" > "$AUTH_MODE_FILE"
log "Authenticated to AWS in region ${AWS_DEFAULT_REGION} (mode: ${aws_auth_mode})."

exit 0
