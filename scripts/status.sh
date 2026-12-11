#!/usr/bin/env bash
# Lists everything in AWS that belongs to you (tag Student=<you>).
# --expect-empty : exit 1 if anything is left (used by make destroy-all)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_student

filters=("Name=tag:Lab,Values=ec2-lab" "Name=tag:Student,Values=$STUDENT")
left=0

inst=$(aws ec2 describe-instances --filters "${filters[@]}" \
  --query 'Reservations[].Instances[?State.Name!=`terminated`][].[InstanceId,State.Name,PublicIpAddress,Tags[?Key==`Name`]|[0].Value]' --output text)
vpcs=$(aws ec2 describe-vpcs --filters "${filters[@]}" --query 'Vpcs[].[VpcId,Tags[?Key==`Name`]|[0].Value]' --output text)
keys=$(aws ec2 describe-key-pairs --filters "${filters[@]}" --query 'KeyPairs[].KeyName' --output text)
stacks=$(aws cloudformation describe-stacks \
  --query "Stacks[?starts_with(StackName, 'ec2lab-$STUDENT-')].[StackName,StackStatus]" --output text)

show() { # title, data
  if [ -n "$2" ]; then
    say "• $1"; while IFS= read -r l; do say "    $l"; done <<<"$2"; left=1
  fi
}
say "🔎 Resources tagged Student=$STUDENT in ${AWS_DEFAULT_REGION:-?}"
show "EC2 instances" "$inst"
show "CloudFormation stacks (incl. CDK)" "$stacks"
show "VPCs" "$vpcs"
show "Key pairs" "$keys"
[ "$left" = 0 ] && say "   (nothing — squeaky clean ✨)"

if [ "${1:-}" = "--expect-empty" ] && [ "$left" = 1 ]; then
  say "⚠️  Something is still there. Re-run 'make destroy-all'; if it persists, tell your instructor."
  exit 1
fi
exit 0
