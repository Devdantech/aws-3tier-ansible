#!/usr/bin/env bash
# Tear down M4 (Auto Scaling group, load balancer, target group, ALB security group).
# Run this BEFORE 99-teardown.sh. Safe to re-run.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib.sh"
require_cli

M4_STATE="$(state_dir)/m4.env"
[[ -f "$M4_STATE" ]] || { echo "No state/m4.env - nothing to tear down."; exit 0; }
source "$M4_STATE"
for v in ALB_SG TG_ARN ALB_ARN; do printf -v "$v" '%s' "${!v:-}"; done
ASG_NAME="${PROJECT_NAME}-asg"

echo_step "Deleting Auto Scaling group ${ASG_NAME} (terminates its instances)"
aws autoscaling delete-auto-scaling-group --auto-scaling-group-name "$ASG_NAME" --force-delete 2>/dev/null || true
for _ in $(seq 1 60); do
  n="$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NAME" --query 'length(AutoScalingGroups)' --output text)"
  [[ "$n" == "0" ]] && break
  sleep 10
done
echo_ok "Auto Scaling group gone"

echo_step "Deleting load balancer (its listener goes with it)"
if [[ -n "$ALB_ARN" ]]; then
  aws elbv2 delete-load-balancer --load-balancer-arn "$ALB_ARN" 2>/dev/null || true
  aws elbv2 wait load-balancers-deleted --load-balancer-arns "$ALB_ARN" 2>/dev/null || true
fi
echo_ok "load balancer gone"

echo_step "Deleting target group"
if [[ -n "$TG_ARN" ]]; then
  for _ in $(seq 1 12); do
    aws elbv2 delete-target-group --target-group-arn "$TG_ARN" 2>/dev/null && break || sleep 5
  done
fi
echo_ok "target group gone"

echo_step "Removing the ALB security group"
SG_WEB="$(grep '^SG_WEB=' "$(state_dir)/ec2.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || true)"
if [[ -n "$SG_WEB" && -n "$ALB_SG" ]]; then
  aws ec2 revoke-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --source-group "$ALB_SG" >/dev/null 2>&1 || true
fi
if [[ -n "$ALB_SG" ]]; then
  for _ in $(seq 1 24); do
    aws ec2 delete-security-group --group-id "$ALB_SG" 2>/dev/null && { echo_ok "ALB security group deleted"; break; } || sleep 10
  done
fi

rm -f "$M4_STATE"
echo_ok "M4 resources removed. Now run ./scripts/99-teardown.sh"
