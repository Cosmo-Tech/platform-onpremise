#!/bin/sh
set -eu

: "${AWS_ACCESS_KEY_ID:?Missing AWS_ACCESS_KEY_ID}"
: "${AWS_SECRET_ACCESS_KEY:?Missing AWS_SECRET_ACCESS_KEY}"
: "${AWS_DEFAULT_REGION:?Missing AWS_DEFAULT_REGION}"
: "${AWS_HOSTED_ZONE_ID:?Missing AWS_HOSTED_ZONE_ID}"
: "${CLUSTER_NAME:?Missing CLUSTER_NAME}"
: "${CLUSTER_DOMAIN:?Missing CLUSTER_DOMAIN}"
: "${CLUSTER_IP:?Missing CLUSTER_IP}"

FQDN="${CLUSTER_NAME}.${CLUSTER_DOMAIN}"

printf '[dns-records] Converging AWS Route53 A records (%s & *.%s -> %s)...\n' \
    "$FQDN" "$FQDN" "$CLUSTER_IP"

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

printf '[dns-records] AWS Route53 A records converged.\n'
exit 0
