#!/bin/sh
set -eu

: "${AWS_DEFAULT_REGION:?Missing AWS_DEFAULT_REGION}"
: "${AWS_HOSTED_ZONE_ID:?Missing AWS_HOSTED_ZONE_ID}"

AWS_CACHE="${DNS_CACHE_DIR:-/tmp}/aws"
export AWS_DEFAULT_REGION
export AWS_CONFIG_FILE="${AWS_CACHE}/config"
export AWS_SHARED_CREDENTIALS_FILE="${AWS_CACHE}/credentials"
AUTH_MODE_FILE="${AWS_CACHE}/.auth_mode"

aws_auth_mode=""
if [ -f "$AUTH_MODE_FILE" ]; then
    aws_auth_mode=$(cat "$AUTH_MODE_FILE")
fi

EXISTING_AK=$(get_kube_secret_key "access-key-id")
EXISTING_SK=$(get_kube_secret_key "secret-access-key")

if [ "$aws_auth_mode" = "iam_dns" ] && [ -n "$EXISTING_AK" ] && [ -n "$EXISTING_SK" ]; then
    log "DNS01 IAM key already active. Ensuring Kubernetes secret metadata..."
    apply_kube_secret \
        --from-literal=provider="aws" \
        --from-literal=access-key-id="$EXISTING_AK" \
        --from-literal=secret-access-key="$EXISTING_SK" \
        --from-literal=region="$AWS_DEFAULT_REGION" \
        --from-literal=hosted-zone-id="$AWS_HOSTED_ZONE_ID" \
        --from-literal=domain-zone="$CLUSTER_DOMAIN"

    exit 0
fi

log "Converging AWS IAM user & DNS01 inline policy..."
IAM_USER="${CLUSTER_NAME}-dns-challenge"
if ! aws iam get-user --user-name "$IAM_USER" >/dev/null 2>&1; then
    aws iam create-user --user-name "$IAM_USER" >/dev/null
fi

POLICY_DOC="/tmp/route53-dns01-policy.json"
cat > "$POLICY_DOC" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "route53:GetChange",
      "Resource": "arn:aws:route53:::change/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "route53:ChangeResourceRecordSets",
        "route53:ListResourceRecordSets"
      ],
      "Resource": "arn:aws:route53:::hostedzone/${AWS_HOSTED_ZONE_ID}"
    },
    {
      "Effect": "Allow",
      "Action": "route53:ListHostedZonesByName",
      "Resource": "*"
    }
  ]
}
EOF
aws iam put-user-policy \
    --user-name "$IAM_USER" \
    --policy-name "dns01-route53-challenge" \
    --policy-document "file://${POLICY_DOC}" >/dev/null
rm -f "$POLICY_DOC"

OLD_KEYS=$(aws iam list-access-keys --user-name "$IAM_USER" --query "AccessKeyMetadata[].AccessKeyId" --output text)
for k in $OLD_KEYS; do
    aws iam delete-access-key --user-name "$IAM_USER" --access-key-id "$k" >/dev/null
done

log "Generating IAM access key for ${IAM_USER}..."
CREDS=$(aws iam create-access-key --user-name "$IAM_USER" --query "AccessKey.[AccessKeyId,SecretAccessKey]" --output text)
ACCESS_KEY_ID=$(printf '%s' "$CREDS" | awk '{print $1}')
SECRET_ACCESS_KEY=$(printf '%s' "$CREDS" | awk '{print $2}')

apply_kube_secret \
    --from-literal=provider="aws" \
    --from-literal=access-key-id="$ACCESS_KEY_ID" \
    --from-literal=secret-access-key="$SECRET_ACCESS_KEY" \
    --from-literal=region="$AWS_DEFAULT_REGION" \
    --from-literal=hosted-zone-id="$AWS_HOSTED_ZONE_ID" \
    --from-literal=domain-zone="$CLUSTER_DOMAIN"

log "AWS Route53 DNS01 bootstrap completed."

exit 0
