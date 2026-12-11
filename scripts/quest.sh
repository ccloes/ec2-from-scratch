#!/usr/bin/env bash
# quest.sh            — show your badges
# quest.sh award NAME — record a badge (called by the Makefile / verify script)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
DIR="$ROOT/.quest"

declare -a ORDER=(tf-up cfn-up cdk-up ssh rdp ssm clean-sweep)
declare -A TITLE=(
  [tf-up]="🏗️  Terraformer      — launched with Terraform"
  [cfn-up]="📚 Stack Master     — launched with CloudFormation"
  [cdk-up]="🧱 Construct Hero   — launched with CDK"
  [ssh]="🐚 Shell Shocked    — SSH'd into a Linux instance"
  [rdp]="🪟 Window Washer    — got an RDP-ready Windows instance"
  [ssm]="🔌 Tunnel Vision    — connected with Session Manager (no open ports)"
  [clean-sweep]="🧹 Clean Sweep     — destroyed EVERYTHING"
)

case "${1:-show}" in
  award)
    name="${2:?badge name}"
    mkdir -p "$DIR"
    if [ ! -f "$DIR/$name" ]; then
      touch "$DIR/$name"
      say ""
      say "🏅 BADGE UNLOCKED: ${TITLE[$name]:-$name}"
      say ""
    fi
    ;;
  show)
    say "🎮 Your quest log"
    n=0
    for b in "${ORDER[@]}"; do
      if [ -f "$DIR/$b" ]; then say "  ✅ ${TITLE[$b]}"; n=$((n + 1)); else say "  ⬜ ${TITLE[$b]}"; fi
    done
    say "  $n/${#ORDER[@]} badges"
    ;;
  *) die "usage: quest.sh [show|award NAME]" ;;
esac
