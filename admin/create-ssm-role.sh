#!/usr/bin/env bash
# One shared IAM role + instance profile that lab instances wear so Session Manager works.
# Students may ATTACH it (iam:PassRole is limited to exactly this role) but cannot create or change roles.
#   usage: create-ssm-role.sh [--delete]
set -uo pipefail
ROLE="ec2lab-ssm-role"; PROFILE="ec2lab-ssm-profile"
MANAGED="arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"

if [ "${1:-}" = "--delete" ]; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$PROFILE" --role-name "$ROLE" 2>/dev/null
  aws iam delete-instance-profile --instance-profile-name "$PROFILE" 2>/dev/null && echo "✅ Deleted instance profile $PROFILE"
  aws iam detach-role-policy --role-name "$ROLE" --policy-arn "$MANAGED" 2>/dev/null
  aws iam delete-role --role-name "$ROLE" 2>/dev/null && echo "✅ Deleted role $ROLE"
  exit 0
fi

TRUST='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'

aws iam get-role --role-name "$ROLE" >/dev/null 2>&1 ||
  aws iam create-role --role-name "$ROLE" --path /ec2lab/ --assume-role-policy-document "$TRUST" \
    --description "EC2 from Scratch: lets lab instances register with SSM Session Manager" \
    --tags Key=Lab,Value=ec2-lab >/dev/null || { echo "❌ could not create role" >&2; exit 1; }

aws iam attach-role-policy --role-name "$ROLE" --policy-arn "$MANAGED" || exit 1

aws iam get-instance-profile --instance-profile-name "$PROFILE" >/dev/null 2>&1 ||
  aws iam create-instance-profile --instance-profile-name "$PROFILE" --path /ec2lab/ \
    --tags Key=Lab,Value=ec2-lab >/dev/null || { echo "❌ could not create instance profile" >&2; exit 1; }

aws iam add-role-to-instance-profile --instance-profile-name "$PROFILE" --role-name "$ROLE" 2>/dev/null || true

echo "✅ SSM role ready: role $ROLE, instance profile $PROFILE"
echo "   Instances launched with it register in Session Manager ~2-5 minutes after boot."
echo "   Students need the matching permissions: run 'make policy' (or 'make update-students')."
