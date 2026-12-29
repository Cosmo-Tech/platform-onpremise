#!/bin/sh
set -eu

: "${AWS_DEFAULT_REGION:?Missing AWS_DEFAULT_REGION}"
: "${AWS_HOSTED_ZONE_ID:?Missing AWS_HOSTED_ZONE_ID}"

AWS_CACHE="${DNS_CACHE_DIR:-/tmp}/aws"
export AWS_DEFAULT_REGION
export AWS_CONFIG_FILE="${AWS_CACHE}/config"
export AWS_SHARED_CREDENTIALS_FILE="${AWS_CACHE}/credentials"

FQDN="${CLUSTER_NAME}.${CLUSTER_DOMAIN}"

log "Converging AWS Route53 A records (${FQDN} & *.${FQDN} -> ${CLUSTER_IP})..."

CHANGE_BATCH="/tmp/route53-batch.json"
cat > "$CHANGE_BATCH" <<EOF
{
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "${FQDN}",
        "Type": "A",
        "TTL": 300,
        "ResourceRecords": [{"Value": "${CLUSTER_IP}"}]
      }
    },
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "*.${FQDN}",
        "Type": "A",
        "TTL": 300,
        "ResourceRecords": [{"Value": "${CLUSTER_IP}"}]
      }
    }
  ]
}
EOF

aws route53 change-resource-record-sets \
    --hosted-zone-id "$AWS_HOSTED_ZONE_ID" \
    --change-batch "file://${CHANGE_BATCH}" >/dev/null
rm -f "$CHANGE_BATCH"

log "AWS Route53 A records converged."

exit 0
