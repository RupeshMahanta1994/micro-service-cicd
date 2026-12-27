#!/usr/bin/env bash
# Backup bucket + IAM role that only the velero service account can use (IRSA).
set -euo pipefail
export AWS_PROFILE=floci AWS_REGION=ap-south-1 AWS_PAGER=""
CLUSTER_NAME=${CLUSTER_NAME:-project-eks}
BUCKET=${BUCKET:-gsharma1298}
ROLE=gsharma1298-role
POLICY=gsharma1298-policy
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null ||
  aws s3api create-bucket --bucket "$BUCKET" \
    --create-bucket-configuration "LocationConstraint=$AWS_REGION" >/dev/null
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled

account=$(aws sts get-caller-identity --query Account --output text)
issuer=$(aws eks describe-cluster --name "$CLUSTER_NAME" --query cluster.identity.oidc.issuer --output text)
oidc=${issuer#https://}

cat >"$work/trust.json" <<JSON
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Federated": "arn:aws:iam::$account:oidc-provider/$oidc"},
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {"StringEquals": {
      "$oidc:sub": "system:serviceaccount:velero:velero",
      "$oidc:aud": "sts.amazonaws.com"
    }}
  }]
}
JSON
cat >"$work/policy.json" <<JSON
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:DeleteObject", "s3:PutObject",
                 "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"],
      "Resource": "arn:aws:s3:::$BUCKET/*"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetBucketLocation"],
      "Resource": "arn:aws:s3:::$BUCKET"
    }
  ]
}
JSON

if aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "$ROLE" --policy-document "file://$work/trust.json"
else
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document "file://$work/trust.json" >/dev/null
fi
aws iam get-policy --policy-arn "arn:aws:iam::$account:policy/$POLICY" >/dev/null 2>&1 ||
  aws iam create-policy --policy-name "$POLICY" --policy-document "file://$work/policy.json" >/dev/null
aws iam attach-role-policy --role-name "$ROLE" --policy-arn "arn:aws:iam::$account:policy/$POLICY"
aws iam list-attached-role-policies --role-name "$ROLE"
echo "Role: arn:aws:iam::$account:role/$ROLE"
