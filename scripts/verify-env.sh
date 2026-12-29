#!/usr/bin/env bash
# Is this computer (or dev container) ready for the lab? Runs when the dev container is created. Needs no AWS keys.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
bad=0
ok() { printf '✅ %s\n' "$*"; }
no() { printf '❌ %s\n' "$*"; bad=1; }

missing=""
for t in aws terraform node npm session-manager-plugin jq curl git make ssh; do
  command -v "$t" >/dev/null 2>&1 || missing="$missing $t"
done
if [ -z "$missing" ]; then ok "Tools: aws, terraform, node, npm, session-manager-plugin, jq, curl, git, make, ssh"
else no "Missing tools:$missing  →  run: make prereqs"; fi
if [[ "$(aws --version 2>&1)" == aws-cli/2* ]]; then ok "AWS CLI version 2"; else no "AWS CLI version 2 is needed"; fi
if [ "$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)" -ge 18 ]; then ok "Node.js $(node --version)"
else no "Node.js 18 or newer is needed (for the CDK quest)"; fi

# ssh refuses a private key that others can read, so chmod has to really work in this folder.
if f="$(mktemp ./.verify-env.XXXXXX 2>/dev/null)"; then
  chmod 600 "$f"
  mode="$(stat -c %a "$f" 2>/dev/null || stat -f %Lp "$f")"
  rm -f "$f"
  if [ "$mode" = 600 ]; then ok "This folder can keep private files private"
  else no "This folder ignores file permissions, so ssh will refuse your key. On Windows, clone the repo inside WSL (README, Step 0)"; fi
else no "Can't write to this folder as $(id -un)"; fi

if git rev-parse --git-dir >/dev/null 2>&1; then
  if git check-ignore -q .env && git check-ignore -q yourname.env; then ok "Git will ignore your .env and your instructor's file"
  else no "Git does not ignore .env files. Check .gitignore"; fi
fi

if [ "$bad" = 0 ]; then echo "🚀 Ready. Next: make setup (README, Step 1)"; else exit 1; fi
