#!/bin/sh
set -eu

FQDN="${CLUSTER_NAME}.${CLUSTER_DOMAIN}"

log "Manual DNS mode enabled. No cloud API calls will be made."
log "Create or verify the following DNS A records manually:"
log "  - ${FQDN} -> ${CLUSTER_IP} (TTL 300)"
log "  - *.${FQDN} -> ${CLUSTER_IP} (TTL 300)"

exit 0
