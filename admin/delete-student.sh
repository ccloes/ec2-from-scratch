#!/usr/bin/env bash
# Tears down ONE student completely: all their tagged AWS resources, then their IAM user + keys.
#   usage: delete-student.sh <name> [--keep-user]
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAME="${1:?usage: delete-student.sh <name> [--keep-user]}"
USER="ec2lab-student-$NAME"

# Kill access first so the student can't rebuild while we sweep.
if [ "${2:-}" != "--keep-user" ]; then
  for k in $(aws iam list-access-keys --user-name "$USER" --query 'AccessKeyMetadata[].AccessKeyId' --output text 2>/dev/null); do
    aws iam update-access-key --user-name "$USER" --access-key-id "$k" --status Inactive
  done
fi

bash "$HERE/sweep.sh" --student "$NAME"; rc=$?

if [ "${2:-}" != "--keep-user" ] && aws iam get-user --user-name "$USER" >/dev/null 2>&1; then
  for k in $(aws iam list-access-keys --user-name "$USER" --query 'AccessKeyMetadata[].AccessKeyId' --output text); do
    aws iam delete-access-key --user-name "$USER" --access-key-id "$k"
  done
  for p in $(aws iam list-attached-user-policies --user-name "$USER" --query 'AttachedPolicies[].PolicyArn' --output text); do
    aws iam detach-user-policy --user-name "$USER" --policy-arn "$p"
  done
  aws iam delete-user --user-name "$USER" && echo "✅ Deleted IAM user $USER"
  rm -f "$HERE/out/$NAME.env"
fi
exit $rc
