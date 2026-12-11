#!/usr/bin/env bash
# Instructor teardown safety net: finds everything tagged Lab=ec2-lab (optionally one Student)
# and deletes it in dependency order. Works no matter what tool (or nobody) created it.
#
#   usage: sweep.sh --student NAME | --all   [--dry-run]
set -uo pipefail
REGION="${REGION:-${AWS_DEFAULT_REGION:-us-west-2}}"
export AWS_DEFAULT_REGION="$REGION"

STUDENT=""; ALL=0; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --student) STUDENT="$2"; shift ;;
    --all) ALL=1 ;;
    --dry-run) DRY=1 ;;
    *) echo "usage: sweep.sh --student NAME | --all [--dry-run]" >&2; exit 2 ;;
  esac; shift
done
[ -n "$STUDENT" ] || [ "$ALL" = 1 ] || { echo "Pick --student NAME or --all" >&2; exit 2; }

FILTERS=("Name=tag:Lab,Values=ec2-lab")
[ -n "$STUDENT" ] && FILTERS+=("Name=tag:Student,Values=$STUDENT")
SCOPE="${STUDENT:-ALL students}"

run() { if [ "$DRY" = 1 ]; then echo "   [dry-run] $*"; else "$@" >/dev/null 2>&1 || return 1; fi; }
retry() { local n=0; until "$@"; do n=$((n + 1)); [ $n -ge 6 ] && return 1; sleep 10; done; }

echo "🧹 Sweeping $SCOPE in $REGION$([ "$DRY" = 1 ] && echo ' (dry run)')"

# 1) CloudFormation / CDK stacks (they delete their own children in the right order)
TAGQ="Tags[?Key=='Lab' && Value=='ec2-lab']"
[ -n "$STUDENT" ] && TAGQ="$TAGQ && Tags[?Key=='Student' && Value=='$STUDENT']"
stacks=$(aws cloudformation describe-stacks --query "Stacks[?$TAGQ].StackName" --output text 2>/dev/null)
for s in $stacks; do
  echo " • stack $s"
  run aws cloudformation delete-stack --stack-name "$s"
done
if [ "$DRY" = 0 ]; then for s in $stacks; do aws cloudformation wait stack-delete-complete --stack-name "$s" 2>/dev/null; done; fi

# 2) Instances (Terraform-built ones, or leftovers)
ids=$(aws ec2 describe-instances --filters "${FILTERS[@]}" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$ids" ]; then
  echo " • terminating instances: $ids"
  # shellcheck disable=SC2086
  run aws ec2 terminate-instances --instance-ids $ids
  # shellcheck disable=SC2086
  [ "$DRY" = 0 ] && aws ec2 wait instance-terminated --instance-ids $ids
fi

# 3) Key pairs
for k in $(aws ec2 describe-key-pairs --filters "${FILTERS[@]}" --query 'KeyPairs[].KeyPairId' --output text); do
  echo " • key pair $k"; run aws ec2 delete-key-pair --key-pair-id "$k"
done

# 4) Stray volumes
for v in $(aws ec2 describe-volumes --filters "${FILTERS[@]}" "Name=status,Values=available" --query 'Volumes[].VolumeId' --output text); do
  echo " • volume $v"; run aws ec2 delete-volume --volume-id "$v"
done

# 5) VPCs and everything inside them
for vpc in $(aws ec2 describe-vpcs --filters "${FILTERS[@]}" --query 'Vpcs[].VpcId' --output text); do
  echo " • VPC $vpc"
  vf="Name=vpc-id,Values=$vpc"
  for eni in $(aws ec2 describe-network-interfaces --filters "$vf" --query 'NetworkInterfaces[?Attachment==`null`].NetworkInterfaceId' --output text); do
    run retry aws ec2 delete-network-interface --network-interface-id "$eni"
  done
  for igw in $(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$vpc" --query 'InternetGateways[].InternetGatewayId' --output text); do
    run aws ec2 detach-internet-gateway --internet-gateway-id "$igw" --vpc-id "$vpc"
    run retry aws ec2 delete-internet-gateway --internet-gateway-id "$igw"
  done
  for rt in $(aws ec2 describe-route-tables --filters "$vf" --query 'RouteTables[?length(Associations[?Main==`true`])==`0`].RouteTableId' --output text); do
    for assoc in $(aws ec2 describe-route-tables --route-table-ids "$rt" --query 'RouteTables[].Associations[?Main==`false`].RouteTableAssociationId' --output text); do
      run aws ec2 disassociate-route-table --association-id "$assoc"
    done
    run retry aws ec2 delete-route-table --route-table-id "$rt"
  done
  for sg in $(aws ec2 describe-security-groups --filters "$vf" --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text); do
    run retry aws ec2 delete-security-group --group-id "$sg"
  done
  for sn in $(aws ec2 describe-subnets --filters "$vf" --query 'Subnets[].SubnetId' --output text); do
    run retry aws ec2 delete-subnet --subnet-id "$sn"
  done
  run retry aws ec2 delete-vpc --vpc-id "$vpc" || echo "   ⚠️  could not delete $vpc yet"
done

# 6) Verify
[ "$DRY" = 1 ] && exit 0
left=$(aws resourcegroupstaggingapi get-resources --tag-filters "Key=Lab,Values=ec2-lab" \
  $([ -n "$STUDENT" ] && echo "Key=Student,Values=$STUDENT") \
  --resource-type-filters ec2:instance ec2:vpc ec2:subnet ec2:security-group ec2:internet-gateway ec2:route-table ec2:key-pair ec2:volume cloudformation:stack \
  --query 'ResourceTagMappingList[].ResourceARN' --output text 2>/dev/null)
if [ -n "$left" ]; then echo "⚠️  Still tagged (may be eventual-consistency lag; re-run in a minute):"; tr '\t' '\n' <<<"$left" | sed 's/^/   /'; exit 1; fi
echo "✅ $SCOPE: nothing left in $REGION"
