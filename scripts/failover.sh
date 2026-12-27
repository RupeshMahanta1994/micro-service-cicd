#!/usr/bin/env bash
# Local stand-in for Route 53 failover routing, which Floci stores but does not
# answer over DNS. The HTTPS listener moves between two target groups instead.
#   ./scripts/failover.sh            check once and switch if needed
#   ./scripts/failover.sh --watch    keep checking every 10 seconds
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"
PRIMARY_NODE=${PRIMARY_NODE:-floci-aws-eks-project-eks}
SECONDARY_NODE=${SECONDARY_NODE:-floci-aws-eks-us-east-1.us-eks}

primary=$(aws elbv2 describe-target-groups --names hr82-primary \
          --query 'TargetGroups[0].TargetGroupArn' --output text)
secondary=$(target_group hr82-secondary "$(node_ip "$SECONDARY_NODE")")
lb=$(aws elbv2 describe-load-balancers --names "$LB_NAME" \
     --query 'LoadBalancers[0].LoadBalancerArn' --output text)
listener=$(aws elbv2 describe-listeners --load-balancer-arn "$lb" \
           --query 'Listeners[?Port==`443`] | [0].ListenerArn' --output text)

# A target group is only health-checked while a listener or rule uses it,
# so keep both attached through one weighted action: 100/0 or 0/100.
route() {
  aws elbv2 modify-listener --listener-arn "$listener" --default-actions "[{
    \"Type\": \"forward\", \"ForwardConfig\": {\"TargetGroups\": [
      {\"TargetGroupArn\": \"$primary\",   \"Weight\": $1},
      {\"TargetGroupArn\": \"$secondary\", \"Weight\": $2}]}}]" >/dev/null
}

current=""
check() {
  local want p s
  p=$(state "$primary"); s=$(state "$secondary")
  want=primary
  if [ "$p" != healthy ] && [ "$s" = healthy ]; then want=secondary; fi
  if [ "$want" != "$current" ]; then
    if [ "$want" = primary ]; then route 100 0; else route 0 100; fi
    current=$want
  fi
  echo "$(date +%T) primary=$p secondary=$s traffic=$want"
}

# First run: attach the secondary group and wait for its first health check.
weights=$(aws elbv2 describe-listeners --listener-arns "$listener" \
  --query 'length(Listeners[0].DefaultActions[0].ForwardConfig.TargetGroups || `[]`)' --output text)
if [ "$weights" != 2 ]; then route 100 0; fi
wait_healthy "$secondary" || echo "Secondary region is not ready; it cannot take over yet." >&2

check
if [ "${1:-}" = --watch ]; then
  while sleep 10; do check; done
fi
