#!/usr/bin/env bash
# Bring EVERY lab student up to date in one go:
#   1. re-render and publish both shared policies (student-policy.json + student-ssm-policy.json)
#      -> managed policies apply to every attached user immediately
#   2. reconcile each lab IAM user: Student/Lab tags correct, both policies attached
#   3. report (or with --strict, remove) anything extra: other attached policies, inline policies, groups
#
#   usage: update-students.sh [--strict]      (env: EXPIRES_HOURS, REGION, INSTANCE_TYPES)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STRICT=0; [ "${1:-}" = "--strict" ] && STRICT=1

bash "$HERE/create-policy.sh" || exit 1

ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
P1="arn:aws:iam::$ACCOUNT:policy/ec2lab/ec2lab-student-policy"
P2="arn:aws:iam::$ACCOUNT:policy/ec2lab/ec2lab-student-ssm-policy"

users=$(aws iam list-users --path-prefix /ec2lab/ --query 'Users[].UserName' --output text)
[ -n "$users" ] || { echo "No lab students yet (make student STUDENT=alice)."; exit 0; }

echo ""
printf '%-26s %-8s %-10s %s\n' "USER" "TAGS" "POLICIES" "NOTES"
issues=0
for u in $users; do
  case "$u" in ec2lab-student-*) ;; *) echo "skipping $u (not a lab student name)"; continue ;; esac
  name="${u#ec2lab-student-}"; notes=""

  aws iam tag-user --user-name "$u" --tags "Key=Student,Value=$name" "Key=Lab,Value=ec2-lab" >/dev/null 2>&1 && tags="ok" || { tags="FAILED"; issues=$((issues + 1)); }

  attached=$(aws iam list-attached-user-policies --user-name "$u" --query 'AttachedPolicies[].PolicyArn' --output text)
  pol="ok"
  for p in "$P1" "$P2"; do
    case " $attached " in *" $p "*) ;; *)
      if aws iam attach-user-policy --user-name "$u" --policy-arn "$p" >/dev/null 2>&1; then notes="$notes attached-$(basename "$p");"
      else pol="FAILED"; issues=$((issues + 1)); fi ;;
    esac
  done

  for p in $attached; do
    [ "$p" = "$P1" ] || [ "$p" = "$P2" ] && continue
    if [ "$STRICT" = 1 ]; then aws iam detach-user-policy --user-name "$u" --policy-arn "$p" && notes="$notes detached-extra;"
    else notes="$notes EXTRA-POLICY($(basename "$p"));"; issues=$((issues + 1)); fi
  done

  for ip in $(aws iam list-user-policies --user-name "$u" --query 'PolicyNames[]' --output text); do
    if [ "$STRICT" = 1 ]; then aws iam delete-user-policy --user-name "$u" --policy-name "$ip" && notes="$notes deleted-inline;"
    else notes="$notes INLINE-POLICY($ip);"; issues=$((issues + 1)); fi
  done

  groups=$(aws iam list-groups-for-user --user-name "$u" --query 'Groups[].GroupName' --output text)
  [ -n "$groups" ] && { notes="$notes IN-GROUP($groups);"; issues=$((issues + 1)); }

  keys=$(aws iam list-access-keys --user-name "$u" --query 'length(AccessKeyMetadata[?Status==`Active`])' --output text)
  printf '%-26s %-8s %-10s %s\n' "$u" "$tags" "$pol" "keys:$keys$notes"
done

echo ""
if [ "$issues" -eq 0 ]; then echo "✅ All lab students are up to date."
else echo "⚠️  $issues item(s) need attention (re-run with --strict to remove extra policies/inline policies; groups must be removed by hand)."; exit 1; fi
