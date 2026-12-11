#!/usr/bin/env bash
# Prints a student policy with placeholders filled in.   usage: render-policy.sh [student-policy.json|student-ssm-policy.json]
# Env: REGION, ACCOUNT, EXPIRES_HOURS (default 24), INSTANCE_TYPES (comma list)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGION="${REGION:-${AWS_DEFAULT_REGION:-us-west-2}}"
ACCOUNT="${ACCOUNT:-$(aws sts get-caller-identity --query Account --output text)}"
EXPIRES_HOURS="${EXPIRES_HOURS:-24}"
INSTANCE_TYPES="${INSTANCE_TYPES:-t3.micro,t3.small,t3a.micro,t2.micro,t4g.micro,t4g.small}"
EXPIRES="${EXPIRES:-$(date -u -d "+${EXPIRES_HOURS} hours" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -v+"${EXPIRES_HOURS}"H +%Y-%m-%dT%H:%M:%SZ)}"

jq --arg r "$REGION" --arg a "$ACCOUNT" --arg e "$EXPIRES" --arg t "$INSTANCE_TYPES" '
  ($t | split(",")) as $types
  | walk(
      if . == ["__INSTANCE_TYPES__"] then $types
      elif type == "string" then gsub("__REGION__"; $r) | gsub("__ACCOUNT__"; $a) | gsub("__EXPIRES__"; $e)
      else . end)' "$HERE/${1:-student-policy.json}"
