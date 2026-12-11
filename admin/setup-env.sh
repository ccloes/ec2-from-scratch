#!/usr/bin/env bash
# Creates admin/.env from admin/.env.sample.   (cd admin && make setup)
#   make setup FORCE=1   overwrite an existing admin/.env
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV="$HERE/.env"; SAMPLE="$HERE/.env.sample"
FORCE=0; [ "${1:-}" = "--force" ] && FORCE=1
die() { printf '❌ %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
[ -f "$SAMPLE" ] || die "admin/.env.sample is missing"

if [ -f "$ENV" ] && [ "$FORCE" = 0 ]; then
  say "ℹ️  admin/.env already exists, leaving it alone (use: make setup FORCE=1 to start over)."
else
  umask 077
  if [ -t 0 ]; then
    say "🎛️  Instructor setup (nothing secret is asked here: use an AWS profile / SSO, not raw admin keys)"
    read -r -p "  AWS profile name for admin access (blank = use your current environment): " profile
    read -r -p "  Region for the class [us-west-2]: " region; region="${region:-us-west-2}"
    read -r -p "  Hours until student keys expire [24]: " hours; hours="${hours:-24}"
    [[ "$hours" =~ ^[0-9]+$ ]] || die "hours must be a number"
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        "#export AWS_PROFILE="*) if [ -n "$profile" ]; then echo "export AWS_PROFILE=$profile"; else echo "$line"; fi ;;
        "export AWS_DEFAULT_REGION="*) echo "export AWS_DEFAULT_REGION=$region" ;;
        "EXPIRES_HOURS="*) echo "EXPIRES_HOURS=$hours" ;;
        *) echo "$line" ;;
      esac
    done <"$SAMPLE" >"$ENV"
  else
    cp "$SAMPLE" "$ENV"
    say "Copied admin/.env.sample → admin/.env. Edit it to taste."
  fi
  chmod 600 "$ENV"
  say "📄 Created admin/.env"
fi

if command -v git >/dev/null 2>&1 && git -C "$HERE" rev-parse --git-dir >/dev/null 2>&1; then
  git -C "$HERE" ls-files --error-unmatch "$ENV" >/dev/null 2>&1 && die "admin/.env is tracked by git! Run: git rm --cached admin/.env"
  git -C "$HERE" check-ignore -q "$ENV" || die "admin/.env is NOT git-ignored. Fix .gitignore first."
fi

if command -v aws >/dev/null 2>&1; then
  # shellcheck disable=SC1090
  if ( set +u; source "$ENV"; aws sts get-caller-identity --query Arn --output text >/dev/null 2>&1 ); then
    say "✅ AWS credentials work. Next: make quota N=<students> && make policy && make student STUDENT=<name>"
  else
    say "⚠️  Couldn't call AWS with these settings. If you use SSO, run: aws sso login --profile <name>"
  fi
else
  say "⚠️  AWS CLI not found. Install it (see the student README: make prereqs)."
fi
