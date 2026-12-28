#!/bin/sh
set -eu

: "${CLUSTER_NAME:?Missing CLUSTER_NAME}"
: "${CLUSTER_DOMAIN:?Missing CLUSTER_DOMAIN}"
: "${CLUSTER_IP:?Missing CLUSTER_IP}"

FQDN="${CLUSTER_NAME}.${CLUSTER_DOMAIN}"

printf '[dns-records] Manual DNS mode enabled. No cloud API calls will be made.\n'
printf '[dns-records] Create or verify the following DNS A records manually:\n'
printf '[dns-records]   - %s -> %s (TTL 300)\n' "$FQDN" "$CLUSTER_IP"
printf '[dns-records]   - *.%s -> %s (TTL 300)\n' "$FQDN" "$CLUSTER_IP"
exit 0
