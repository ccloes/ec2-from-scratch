#!/usr/bin/env bash
# Prints the CIDR allowed to reach your instances (your public IP as /32).
# Override with MY_CIDR=203.0.113.7/32 if you are behind a VPN/proxy that confuses detection.
set -euo pipefail
if [ -n "${MY_CIDR:-}" ]; then echo "$MY_CIDR"; exit 0; fi
ip=$(curl -fsS --max-time 10 https://checkip.amazonaws.com | tr -d '[:space:]') ||
  { echo "Could not detect your public IP. Set MY_CIDR=x.x.x.x/32 and retry." >&2; exit 1; }
echo "$ip/32"
