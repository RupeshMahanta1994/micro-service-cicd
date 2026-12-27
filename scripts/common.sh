#!/usr/bin/env bash
# Shared by https-domain.sh and failover.sh
export AWS_PROFILE=floci AWS_REGION=ap-south-1 AWS_PAGER=""
DOMAIN=${DOMAIN:-hr82.online}
LB_NAME=hr82-alb

# Stop unless the profile points at Floci on this machine.
case "$(aws configure get endpoint_url || true)" in
  http://localhost:4566) ;;
  *) echo "Profile floci does not point at http://localhost:4566 - run scripts/floci-login.sh" >&2; exit 1 ;;
esac

# Address of an EKS node container on Floci's Docker network.
node_ip() {
  local ip
  ip=$(docker inspect -f '{{with index .NetworkSettings.Networks "floci_default"}}{{.IPAddress}}{{end}}' "$1")
  [ -n "$ip" ] || { echo "Container $1 has no address on floci_default" >&2; return 1; }
  echo "$ip"
}

# target_group NAME IP -> prints the ARN of a target group that holds only IP:80
target_group() {
  local arn vpc old
  arn=$(aws elbv2 describe-target-groups --names "$1" \
        --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null) || {
    vpc=$(aws ec2 describe-vpcs --filters Name=tag:Name,Values=project-vpc \
          --query 'Vpcs[0].VpcId' --output text)
    arn=$(aws elbv2 create-target-group --name "$1" --protocol HTTP --port 80 \
          --vpc-id "$vpc" --target-type ip --health-check-path /_healthz \
          --health-check-interval-seconds 10 \
          --query 'TargetGroups[0].TargetGroupArn' --output text)
  }
  for old in $(aws elbv2 describe-target-health --target-group-arn "$arn" \
               --query 'TargetHealthDescriptions[].Target.Id' --output text); do
    [ "$old" = "$2" ] || aws elbv2 deregister-targets --target-group-arn "$arn" --targets "Id=$old,Port=80" >&2
  done
  aws elbv2 register-targets --target-group-arn "$arn" --targets "Id=$2,Port=80" >&2
  echo "$arn"
}

# state ARN -> healthy / unhealthy / initial
state() {
  aws elbv2 describe-target-health --target-group-arn "$1" \
    --query 'TargetHealthDescriptions[0].TargetHealth.State' --output text
}

wait_healthy() {
  for _ in $(seq 30); do
    [ "$(state "$1")" = healthy ] && return 0
    sleep 3
  done
  echo "Target is not healthy:" >&2
  aws elbv2 describe-target-health --target-group-arn "$1" >&2
  return 1
}
