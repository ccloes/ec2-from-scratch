#!/usr/bin/env bash
# Verifies tools + credentials. Extra args = extra tools to require (terraform, node).
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

missing=()
for t in aws ssh curl "$@"; do
  command -v "$t" >/dev/null 2>&1 || missing+=("$t")
done
if [ "${#missing[@]}" -gt 0 ]; then
  die "Missing tools: ${missing[*]}  →  run: make prereqs"
fi
if [[ " $* " == *" node "* ]]; then command -v npm >/dev/null || die "npm is missing → run: make prereqs"; fi

aws --version 2>&1 | grep -q '^aws-cli/2' || die "AWS CLI v2 required (found: $(aws --version 2>&1)). Run: make prereqs"

require_student

if ! arn=$(aws sts get-caller-identity --query Arn --output text 2>&1); then
  die "AWS credentials are not working:
   $arn
   No .env yet? Run: make setup   (or: make setup FROM=<file your instructor sent>)"
fi

if [ "${ALLOW_ANY_IDENTITY:-0}" != "1" ] && [[ "$arn" != *"user/ec2lab/ec2lab-student-$STUDENT" ]]; then
  die "You are authenticated as:
   $arn
 but this lab expects ...user/ec2lab/ec2lab-student-$STUDENT
 Refusing to continue so we never touch the wrong account. Check your .env."
fi

say "✅ Tools OK, credentials OK ($arn), region ${AWS_DEFAULT_REGION:-?}"
