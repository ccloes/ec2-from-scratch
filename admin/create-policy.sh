#!/usr/bin/env bash
# Creates (or updates in place) the TWO shared managed policies all students use:
#   ec2lab-student-policy      EC2 networking/instances + CloudFormation (fenced by tags)
#   ec2lab-student-ssm-policy  Session Manager (shell, SSH-over-SSM, RDP port-forward) + PassRole of the lab SSM role
# Managed policies apply to every attached student immediately. Re-run any time to extend the expiry
# or change allowed instance types: no per-student work needed.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
export ACCOUNT
# One expiry for both policies, computed once.
export EXPIRES="${EXPIRES:-$(date -u -d "+${EXPIRES_HOURS:-24} hours" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -v+"${EXPIRES_HOURS:-24}"H +%Y-%m-%dT%H:%M:%SZ)}"

publish() { # <policy name> <json file>
  local name="$1" file="$2" arn doc
  arn="arn:aws:iam::$ACCOUNT:policy/ec2lab/$name"
  doc="$(mktemp)"
  bash "$HERE/render-policy.sh" "$file" >"$doc"
  echo "$name: $(jq -c . "$doc" | wc -c) chars (managed policy limit is 6144 excluding whitespace)"
  if aws iam get-policy --policy-arn "$arn" >/dev/null 2>&1; then
    # Managed policies keep max 5 versions: drop the oldest non-default one if full.
    local count old
    count=$(aws iam list-policy-versions --policy-arn "$arn" --query 'length(Versions)' --output text)
    if [ "$count" -ge 5 ]; then
      old=$(aws iam list-policy-versions --policy-arn "$arn" \
        --query 'sort_by(Versions[?IsDefaultVersion==`false`], &CreateDate)[0].VersionId' --output text)
      aws iam delete-policy-version --policy-arn "$arn" --version-id "$old"
    fi
    aws iam create-policy-version --policy-arn "$arn" --policy-document "file://$doc" --set-as-default >/dev/null
    echo "✅ Updated $arn"
  else
    aws iam create-policy --policy-name "$name" --path /ec2lab/ \
      --description "EC2 from Scratch student policy ($name)" --policy-document "file://$doc" >/dev/null
    echo "✅ Created $arn"
  fi
  rm -f "$doc"
}

publish ec2lab-student-policy student-policy.json
publish ec2lab-student-ssm-policy student-ssm-policy.json
echo "   Students are locked out after: $EXPIRES"
