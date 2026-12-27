#!/usr/bin/env bash
# Steps 24-28 in one go, inside Floci:
#   hosted zone -> certificate -> ALB with HTTPS -> A (alias) record.
# Safe to run again; run it again if the EKS node container was recreated.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"
PRIMARY_NODE=${PRIMARY_NODE:-floci-aws-eks-project-eks}

ip=$(node_ip "$PRIMARY_NODE")

echo "1) Route 53 hosted zone"
zone=$(aws route53 list-hosted-zones-by-name --dns-name "$DOMAIN" \
       --query "HostedZones[?Name=='$DOMAIN.'] | [0].Id" --output text)
if [ "$zone" = None ]; then
  zone=$(aws route53 create-hosted-zone --name "$DOMAIN" \
         --caller-reference "$(date +%s)" --query HostedZone.Id --output text)
fi

echo "2) ACM certificate"
cert=$(aws acm list-certificates \
       --query "CertificateSummaryList[?DomainName=='$DOMAIN'] | [0].CertificateArn" --output text)
if [ "$cert" = None ]; then
  cert=$(aws acm request-certificate --domain-name "$DOMAIN" \
         --validation-method DNS --query CertificateArn --output text)
fi
aws acm wait certificate-validated --certificate-arn "$cert"

echo "3) Application Load Balancer"
tg=$(target_group hr82-primary "$ip")
if ! lb=$(aws elbv2 describe-load-balancers --names "$LB_NAME" \
          --query 'LoadBalancers[0].LoadBalancerArn' --output text 2>/dev/null); then
  s1=$(aws ec2 describe-subnets --filters Name=tag:Name,Values=Public-Subnet-1 --query 'Subnets[0].SubnetId' --output text)
  s2=$(aws ec2 describe-subnets --filters Name=tag:Name,Values=Public-subnet2 --query 'Subnets[0].SubnetId' --output text)
  sg=$(aws ec2 describe-security-groups --filters Name=tag:Name,Values=project-sg --query 'SecurityGroups[0].GroupId' --output text)
  lb=$(aws elbv2 create-load-balancer --name "$LB_NAME" --subnets "$s1" "$s2" \
       --security-groups "$sg" --query 'LoadBalancers[0].LoadBalancerArn' --output text)
  aws elbv2 create-listener --load-balancer-arn "$lb" --protocol HTTPS --port 443 \
    --certificates "CertificateArn=$cert" \
    --default-actions "Type=forward,TargetGroupArn=$tg" >/dev/null
  aws elbv2 create-listener --load-balancer-arn "$lb" --protocol HTTP --port 80 \
    --default-actions 'Type=redirect,RedirectConfig={Protocol=HTTPS,Port=443,StatusCode=HTTP_301}' >/dev/null
fi
wait_healthy "$tg"

echo "4) Route 53 alias record"
read -r dns lbzone < <(aws elbv2 describe-load-balancers --names "$LB_NAME" \
  --query 'LoadBalancers[0].[DNSName,CanonicalHostedZoneId]' --output text)
aws route53 change-resource-record-sets --hosted-zone-id "$zone" --change-batch "{
  \"Changes\": [{\"Action\": \"UPSERT\", \"ResourceRecordSet\": {
    \"Name\": \"$DOMAIN\", \"Type\": \"A\",
    \"AliasTarget\": {\"HostedZoneId\": \"$lbzone\", \"DNSName\": \"$dns\", \"EvaluateTargetHealth\": true}}}]}" >/dev/null

echo "Done: https://$DOMAIN -> $LB_NAME -> $ip:80"
