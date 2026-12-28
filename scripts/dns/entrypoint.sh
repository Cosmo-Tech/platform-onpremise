#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

KUBE_SECRET_NAME="dns01-challenge"
KUBE_SECRET_NS="default"
DNS_PROVIDER="${DNS_PROVIDER:-azure}"


log() {
    printf '[dns-bootstrap] %s\n' "$*"
}


err() {
    printf '[dns-bootstrap] error: %s\n' "$*" >&2
    exit 1
}


kctl() {
    if [ -n "${KUBE_SERVER:-}" ]; then
        kubectl --server="$KUBE_SERVER" "$@"
    else
        kubectl "$@"
    fi
}


b64_decode() {
    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import sys, base64; sys.stdout.write(base64.b64decode(sys.stdin.read().strip()).decode("utf-8"))'
    else
        openssl base64 -d -A
    fi
}


get_kube_secret_key() {
    key_escaped=$(printf '%s' "$1" | sed 's/\./\\./g; s/-/\\-/g')
    raw_val=$(kctl get secret "$KUBE_SECRET_NAME" -n "$KUBE_SECRET_NS" -o "jsonpath={.data.${key_escaped}}" 2>/dev/null || true)
    if [ -n "$raw_val" ]; then
        printf '%s' "$raw_val" | b64_decode
    fi
}


apply_kube_secret() {
    umask_old=$(umask)
    umask 077
    secret_file="/tmp/dns-secret.yaml"
    kctl create secret generic "$KUBE_SECRET_NAME" \
        --namespace "$KUBE_SECRET_NS" \
        "$@" \
        --dry-run=client -o yaml > "$secret_file"
    umask "$umask_old"
    kctl apply -f "$secret_file" >/dev/null
    rm -f "$secret_file"
}


: "${CLUSTER_IP:?error: missing CLUSTER_IP}"
: "${CLUSTER_NAME:?error: missing CLUSTER_NAME}"
: "${CLUSTER_DOMAIN:?error: missing CLUSTER_DOMAIN}"

PROVIDER_DIR="${SCRIPT_DIR}/providers/${DNS_PROVIDER}"
RECORDS_SCRIPT="${PROVIDER_DIR}/records.sh"
DNS01_SCRIPT="${PROVIDER_DIR}/dns01.sh"

[ -f "$RECORDS_SCRIPT" ] || err "script not found: $RECORDS_SCRIPT"
[ -f "$DNS01_SCRIPT" ] || err "script not found: $DNS01_SCRIPT"


# 1. DNS A records
log "running DNS A records setup for provider '$DNS_PROVIDER'..."
/bin/sh "$RECORDS_SCRIPT"


# 2. DNS01 challenge credentials & Kubernetes secret
if ! kctl get namespace "$KUBE_SECRET_NS" >/dev/null 2>&1; then
    kctl create namespace "$KUBE_SECRET_NS" >/dev/null
fi

log "running DNS01 challenge setup for provider '$DNS_PROVIDER'..."
# shellcheck disable=SC1090
. "$DNS01_SCRIPT"


exit 0
