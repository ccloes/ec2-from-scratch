#!/usr/bin/env bash
# key.sh create|delete  — one RSA key pair per student, shared by all three methods.
# RSA (not ed25519) because Windows password decryption needs an RSA key.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_student

exists() { aws ec2 describe-key-pairs --key-names "$KEY_NAME" >/dev/null 2>&1; }

case "${1:-}" in
  create)
    if exists; then
      [ -f "$KEY_FILE" ] || die "Key pair $KEY_NAME exists in AWS but $KEY_FILE is missing. Run: make key-reset"
      say "🔑 Key pair $KEY_NAME already exists"
      exit 0
    fi
    umask 077
    mkdir -p "$ROOT/.keys"
    tmp="$KEY_FILE.tmp"
    aws ec2 create-key-pair --key-name "$KEY_NAME" --key-type rsa --key-format pem \
      --tag-specifications "ResourceType=key-pair,Tags=[{Key=Name,Value=$KEY_NAME},{Key=Lab,Value=ec2-lab},{Key=Student,Value=$STUDENT}]" \
      --query KeyMaterial --output text >"$tmp"
    mv "$tmp" "$KEY_FILE"
    chmod 400 "$KEY_FILE"
    say "🔑 Created key pair $KEY_NAME → .keys/$KEY_NAME.pem (keep it secret; it is deleted by make destroy-all)"
    ;;
  delete)
    if exists; then
      aws ec2 delete-key-pair --key-name "$KEY_NAME" >/dev/null
      say "🔑 Deleted key pair $KEY_NAME"
    fi
    rm -f "$KEY_FILE"
    ;;
  *) die "usage: key.sh create|delete" ;;
esac
