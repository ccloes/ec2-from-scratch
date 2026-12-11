#!/usr/bin/env bash
# Shows the account limits a class can hit, and what N students need.
#   usage: quota.sh [N_STUDENTS] [--request]
# Defaults are tiny: 5 VPCs / 5 internet gateways per region, and vCPU limits that can be as low as 5.
set -uo pipefail
N="${1:-10}"; REQUEST="${2:-}"
REGION="${REGION:-${AWS_DEFAULT_REGION:-us-west-2}}"
export AWS_DEFAULT_REGION="$REGION"

q() { aws service-quotas get-service-quota --service-code "$1" --quota-code "$2" --query 'Quota.Value' --output text 2>/dev/null || echo "?"; }

vpcs=$(q vpc L-F678F1CE); igws=$(q vpc L-A4707A72); vcpu=$(q ec2 L-1216C47A)
used_vpcs=$(aws ec2 describe-vpcs --query 'length(Vpcs)' --output text)

# Each method = 1 VPC + 1 IGW + 2 instances x 2 vCPU (t3.micro/small). Students should run one method at a time,
# but may run all three, so we size for the worst case and the recommended case.
need_vpc_seq=$((N + used_vpcs)); need_vpc_all=$((N * 3 + used_vpcs))
need_vcpu_seq=$((N * 4)); need_vcpu_all=$((N * 12))

cat <<EOF
Region $REGION — planning for $N students
                                   current limit | need (1 method at a time) | need (all 3 at once)
  VPCs per Region (L-F678F1CE)       $vpcs         | $need_vpc_seq (incl. $used_vpcs existing)   | $need_vpc_all
  Internet gateways (L-A4707A72)     $igws         | $need_vpc_seq                          | $need_vpc_all
  Running Standard vCPUs (L-1216C47A) $vcpu        | $need_vcpu_seq                         | $need_vcpu_all
EOF

if [ "$REQUEST" = "--request" ]; then
  aws service-quotas request-service-quota-increase --service-code vpc --quota-code L-F678F1CE --desired-value "$need_vpc_all"
  aws service-quotas request-service-quota-increase --service-code vpc --quota-code L-A4707A72 --desired-value "$need_vpc_all"
  aws service-quotas request-service-quota-increase --service-code ec2 --quota-code L-1216C47A --desired-value "$need_vcpu_all"
  echo "Requested increases for the 'all 3 at once' column. VPC/IGW usually approve instantly; vCPU can take hours — request EARLY."
else
  echo "Add --request to ask AWS for the 'all 3 at once' numbers."
fi
