#!/usr/bin/env bash
# API KEY CREATION SCRIPT
# Creates one IAM user for one student, with ONLY the shared lab policy, and writes a hand-out
# file (admin/out/<name>.env) the student saves as ".env" in their copy of the repo.
#
#   usage: create-student.sh <name> [--rotate]
#   name : 2-16 chars, lowercase letters/digits, starts with a letter (this is the namespace)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAME="${1:-}"; ROTATE="${2:-}"
REGION="${REGION:-${AWS_DEFAULT_REGION:-us-west-2}}"
[[ "$NAME" =~ ^[a-z][a-z0-9]{1,15}$ ]] || { echo "❌ name must be 2-16 chars: lowercase letters/digits, starting with a letter" >&2; exit 1; }

ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
POLICY_ARN="arn:aws:iam::$ACCOUNT:policy/ec2lab/ec2lab-student-policy"
SSM_POLICY_ARN="arn:aws:iam::$ACCOUNT:policy/ec2lab/ec2lab-student-ssm-policy"
USER="ec2lab-student-$NAME"
OUT="$HERE/out"; mkdir -p "$OUT"; chmod 700 "$OUT"

for p in "$POLICY_ARN" "$SSM_POLICY_ARN"; do
  aws iam get-policy --policy-arn "$p" >/dev/null 2>&1 ||
    { echo "❌ Shared policy not found ($p). Run first: make policy" >&2; exit 1; }
done
aws iam get-instance-profile --instance-profile-name ec2lab-ssm-profile >/dev/null 2>&1 ||
  echo "⚠️  SSM instance profile missing: run 'make ssm-role' before students launch (or they must use SSM_PROFILE=)"

if aws iam get-user --user-name "$USER" >/dev/null 2>&1; then
  [ "$ROTATE" = "--rotate" ] || { echo "❌ $USER already exists. Use --rotate to issue a new key, or 'make teardown STUDENT=$NAME' first." >&2; exit 1; }
  for k in $(aws iam list-access-keys --user-name "$USER" --query 'AccessKeyMetadata[].AccessKeyId' --output text); do
    aws iam delete-access-key --user-name "$USER" --access-key-id "$k"
  done
else
  # The Student tag is what the policy keys off: ${aws:PrincipalTag/Student}
  aws iam create-user --user-name "$USER" --path /ec2lab/ \
    --tags "Key=Student,Value=$NAME" "Key=Lab,Value=ec2-lab" >/dev/null
fi
for p in "$POLICY_ARN" "$SSM_POLICY_ARN"; do aws iam attach-user-policy --user-name "$USER" --policy-arn "$p"; done

read -r AKID SECRET < <(aws iam create-access-key --user-name "$USER" \
  --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)

FILE="$OUT/$NAME.env"
umask 077
cat >"$FILE" <<EOF
# EC2 from Scratch credentials for "$NAME". Save as .env in the repo root. Do not share or commit.
export AWS_ACCESS_KEY_ID=$AKID
export AWS_SECRET_ACCESS_KEY=$SECRET
export AWS_DEFAULT_REGION=$REGION
export STUDENT=$NAME
EOF
chmod 600 "$FILE"

echo "✅ Student '$NAME' ready  (IAM user $USER, region $REGION)"
echo "   Hand-out file: admin/out/$NAME.env   ← send via a secure channel (not a public Slack channel)"
echo "   Student runs: make setup FROM=<path to that file>   (creates their git-ignored .env, chmod 600)"
echo "   Keys take ~10 seconds to become active."
