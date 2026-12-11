#!/usr/bin/env bash
# Creates your private .env from .env.sample.   (make setup)
#   make setup                         interactive: asks for your name, key id and secret
#   make setup FROM=~/Downloads/x.env  use the file your instructor sent you
#   make setup FORCE=1                 overwrite an existing .env
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV="$ROOT/.env"; SAMPLE="$ROOT/.env.sample"
FROM=""; FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --from) FROM="${2:?--from needs a file}"; shift ;;
    --force) FORCE=1 ;;
    *) echo "usage: setup-env.sh [--from FILE] [--force]" >&2; exit 2 ;;
  esac; shift
done
die() { printf '❌ %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

[ -f "$SAMPLE" ] || die ".env.sample is missing from the repo root"

# --- Safety: .env must be ignored by git and never tracked
guard_git() {
  command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 || return 0
  if git -C "$ROOT" ls-files --error-unmatch .env >/dev/null 2>&1; then
    die ".env is tracked by git! Run: git rm --cached .env   and commit, then re-run."
  fi
  git -C "$ROOT" check-ignore -q .env || die ".env is NOT git-ignored. Add a line '.env' to .gitignore before continuing."
}

if [ -f "$ENV" ] && [ "$FORCE" = 0 ]; then
  say "ℹ️  .env already exists, leaving it alone (use: make setup FORCE=1 to start over)."
else
  umask 077
  if [ -n "$FROM" ]; then
    [ -f "$FROM" ] || die "File not found: $FROM"
    cp "$FROM" "$ENV"
    say "📄 Copied $FROM → .env"
  elif [ -t 0 ]; then
    say "🔐 Let's create your .env (your secret is typed hidden and is stored only in .env)"
    read -r -p "  Your lab name (STUDENT, e.g. alice): " student
    read -r -p "  AWS access key id (starts with AKIA): " akid
    read -r -s -p "  AWS secret access key (hidden): " secret; echo
    read -r -p "  Region [us-west-2]: " region; region="${region:-us-west-2}"
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        "export AWS_ACCESS_KEY_ID="*) echo "export AWS_ACCESS_KEY_ID=$akid" ;;
        "export AWS_SECRET_ACCESS_KEY="*) echo "export AWS_SECRET_ACCESS_KEY=$secret" ;;
        "export AWS_DEFAULT_REGION="*) echo "export AWS_DEFAULT_REGION=$region" ;;
        "export STUDENT="*) echo "export STUDENT=$student" ;;
        *) echo "$line" ;;
      esac
    done <"$SAMPLE" >"$ENV"
    unset secret
    say "📄 Created .env from .env.sample"
  else
    cp "$SAMPLE" "$ENV"
    say "📄 Copied .env.sample → .env. Now open .env in an editor and replace the placeholder values."
  fi
  chmod 600 "$ENV"
fi

guard_git

# --- Validate what's in .env (never prints the secret)
# shellcheck disable=SC1090
( set +u; source "$ENV"
  problems=0
  [[ "${STUDENT:-}" =~ ^[a-z][a-z0-9]{1,15}$ ]] && [ "$STUDENT" != "yourname" ] || { say "⚠️  STUDENT is not set to your lab name yet"; problems=1; }
  [[ "${AWS_ACCESS_KEY_ID:-}" =~ ^(AKIA|ASIA)[A-Z0-9]{12,}$ ]] && [[ "$AWS_ACCESS_KEY_ID" != *XXXX* ]] || { say "⚠️  AWS_ACCESS_KEY_ID still looks like a placeholder"; problems=1; }
  [ -n "${AWS_SECRET_ACCESS_KEY:-}" ] && [[ "$AWS_SECRET_ACCESS_KEY" != replace-with* ]] || { say "⚠️  AWS_SECRET_ACCESS_KEY still looks like a placeholder"; problems=1; }
  exit $problems ) && ok=1 || ok=0

perm=$(stat -c %a "$ENV" 2>/dev/null || stat -f %Lp "$ENV")
say "🔒 .env permissions: $perm (should be 600), git-ignored: yes"
if [ "$ok" = 1 ]; then say "✅ .env looks good. Next: make check"; else say "✏️  Edit .env, then run: make check"; fi
