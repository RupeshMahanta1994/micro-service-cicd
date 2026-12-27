#!/usr/bin/env bash
# Replaces "aws configure" with real keys. Creates an IAM user inside Floci and
# saves its key in the AWS CLI profile "floci". Safe to run again.
set -euo pipefail
ENDPOINT=http://localhost:4566
USER_NAME=devops-admin
export AWS_PAGER=""

who=""
if [ "$(aws --profile floci configure get endpoint_url 2>/dev/null || true)" = "$ENDPOINT" ]; then
  who=$(aws --profile floci sts get-caller-identity --query Arn --output text 2>/dev/null || true)
fi
if [[ "$who" == *":user/$USER_NAME" ]]; then
  echo "Profile floci already works."
else
  # "test/test" is enough for the APIs, but Floci refuses it for kubectl,
  # so make a proper key.
  root() { AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=ap-south-1 \
             aws --endpoint-url "$ENDPOINT" "$@"; }
  root iam get-user --user-name "$USER_NAME" >/dev/null 2>&1 ||
    root iam create-user --user-name "$USER_NAME" >/dev/null
  root iam attach-user-policy --user-name "$USER_NAME" \
    --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
  read -r id secret < <(root iam create-access-key --user-name "$USER_NAME" \
    --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
  aws configure set aws_access_key_id "$id" --profile floci
  aws configure set aws_secret_access_key "$secret" --profile floci
  aws configure set region ap-south-1 --profile floci
  aws configure set output json --profile floci
  aws configure set endpoint_url "$ENDPOINT" --profile floci
fi
aws --profile floci sts get-caller-identity
echo 'Now run:  export AWS_PROFILE=floci'
