#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

KUBE_SECRET_NAME="dns01-challenge"
KUBE_SECRET_NS="default"
DNS_PROVIDER="${DNS_PROVIDER:-manual}"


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
    elif command -v openssl >/dev/null 2>&1; then
        openssl base64 -d -A
    else
        base64 -d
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
if [ ! -d "$PROVIDER_DIR" ]; then
    err "provider directory not found: $PROVIDER_DIR"
fi

if ! kctl get namespace "$KUBE_SECRET_NS" >/dev/null 2>&1; then
    kctl create namespace "$KUBE_SECRET_NS" >/dev/null
fi

found_scripts="false"
for step_script in "${PROVIDER_DIR}"/*.sh; do
    [ -f "$step_script" ] || continue
    found_scripts="true"
    log "executing $(basename "$step_script") (provider: $DNS_PROVIDER)..."
    # Run in a subshell so helpers are inherited and 'exit 0' cleanly exits only the step
    # shellcheck disable=SC1090
    ( . "$step_script" )
done

if [ "$found_scripts" = "false" ]; then
    err "no .sh scripts found in $PROVIDER_DIR"
fi

log "all steps completed for provider '$DNS_PROVIDER'."

exit 0
