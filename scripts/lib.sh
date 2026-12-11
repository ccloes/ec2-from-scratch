#!/usr/bin/env bash
# Shared helpers. Sourced by the other scripts.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

say() { printf '%s\n' "$*"; }
die() { printf '❌ %s\n' "$*" >&2; exit 1; }

require_student() {
  [[ "${STUDENT:-}" =~ ^[a-z][a-z0-9]{1,15}$ ]] ||
    die "STUDENT must be 2-16 chars: lowercase letters/digits, starting with a letter. Set it in your .env file."
  PREFIX="ec2lab-$STUDENT"
  KEY_NAME="$PREFIX-key"
  KEY_FILE="$ROOT/.keys/$KEY_NAME.pem"
}

# tf|terraform -> terraform, cfn|cloudformation -> cloudformation, cdk -> cdk
norm_method() {
  case "$1" in
    tf | terraform) echo terraform ;;
    cfn | cloudformation) echo cloudformation ;;
    cdk) echo cdk ;;
    *) die "Unknown method '$1' (use tf, cfn or cdk)" ;;
  esac
}
