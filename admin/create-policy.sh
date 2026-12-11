#!/usr/bin/env bash
# Creates (or updates in place) the ONE shared managed policy all students use.
# Re-run any time to extend the expiry or change allowed instance types — no per-student work needed.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
export ACCOUNT
POLICY_ARN="arn:aws:iam::$ACCOUNT:policy/ec2lab/ec2lab-student-policy"
doc="$(mktemp)"; trap 'rm -f "$doc"' EXIT
bash "$HERE/render-policy.sh" >"$doc"

size=$(jq -c . "$doc" | wc -c)
echo "Policy size: $size chars (managed policy limit is 6144 excluding whitespace)"

if aws iam get-policy --policy-arn "$POLICY_ARN" >/dev/null 2>&1; then
  # Managed policies keep max 5 versions: drop the oldest non-default one if full.
  count=$(aws iam list-policy-versions --policy-arn "$POLICY_ARN" --query 'length(Versions)' --output text)
  if [ "$count" -ge 5 ]; then
    old=$(aws iam list-policy-versions --policy-arn "$POLICY_ARN" \
      --query 'sort_by(Versions[?IsDefaultVersion==`false`], &CreateDate)[0].VersionId' --output text)
    aws iam delete-policy-version --policy-arn "$POLICY_ARN" --version-id "$old"
  fi
  aws iam create-policy-version --policy-arn "$POLICY_ARN" --policy-document "file://$doc" --set-as-default >/dev/null
  echo "✅ Updated $POLICY_ARN"
else
  aws iam create-policy --policy-name ec2lab-student-policy --path /ec2lab/ \
    --description "EC2 from Scratch: students can only build/destroy tagged EC2 networking + instances" \
    --policy-document "file://$doc" >/dev/null
  echo "✅ Created $POLICY_ARN"
fi
echo "   Expires (students are locked out after): $(jq -r '.Statement[0].Condition.DateGreaterThan."aws:CurrentTime"' "$doc")"
