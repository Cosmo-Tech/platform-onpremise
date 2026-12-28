#!/bin/sh
set -eu

: "${AWS_ACCESS_KEY_ID:?Missing AWS_ACCESS_KEY_ID}"
: "${AWS_SECRET_ACCESS_KEY:?Missing AWS_SECRET_ACCESS_KEY}"
: "${AWS_DEFAULT_REGION:?Missing AWS_DEFAULT_REGION}"
: "${AWS_HOSTED_ZONE_ID:?Missing AWS_HOSTED_ZONE_ID}"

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

EXISTING_AK=$(get_kube_secret_key "access-key-id")
EXISTING_SK=$(get_kube_secret_key "secret-access-key")

KEY_VALID="false"
if [ -n "$EXISTING_AK" ] && [ -n "$EXISTING_SK" ]; then
    ALL_KEYS=$(aws iam list-access-keys --user-name "$IAM_USER" --query "AccessKeyMetadata[].AccessKeyId" --output text)
    for k in $ALL_KEYS; do
        if [ "$k" = "$EXISTING_AK" ]; then
            KEY_VALID="true"
            break
        fi
    done
fi

if [ "$KEY_VALID" = "false" ]; then
    log "Generating IAM access key for ${IAM_USER}..."
    OLD_KEYS=$(aws iam list-access-keys --user-name "$IAM_USER" --query "AccessKeyMetadata[].AccessKeyId" --output text)
    for k in $OLD_KEYS; do
        aws iam delete-access-key --user-name "$IAM_USER" --access-key-id "$k" >/dev/null
    done

    CREDS=$(aws iam create-access-key --user-name "$IAM_USER" --query "AccessKey.[AccessKeyId,SecretAccessKey]" --output text)
    ACCESS_KEY_ID=$(printf '%s' "$CREDS" | awk '{print $1}')
    SECRET_ACCESS_KEY=$(printf '%s' "$CREDS" | awk '{print $2}')
else
    log "Reusing existing valid IAM access key from Kubernetes."
    ACCESS_KEY_ID="$EXISTING_AK"
    SECRET_ACCESS_KEY="$EXISTING_SK"
fi

apply_kube_secret \
    --from-literal=provider="aws" \
    --from-literal=access-key-id="$ACCESS_KEY_ID" \
    --from-literal=secret-access-key="$SECRET_ACCESS_KEY" \
    --from-literal=region="$AWS_DEFAULT_REGION" \
    --from-literal=hosted-zone-id="$AWS_HOSTED_ZONE_ID" \
    --from-literal=domain-zone="$CLUSTER_DOMAIN"

log "AWS Route53 DNS01 bootstrap completed."
exit 0
