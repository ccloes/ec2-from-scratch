#!/usr/bin/env bash
# Installs everything the lab needs: AWS CLI v2, Terraform, Node.js (for CDK), jq, git, make, Session Manager plugin.
# Supports macOS (Homebrew), Debian/Ubuntu/WSL (apt) and Fedora/RHEL/Amazon Linux (dnf).
# Safe to re-run: skips anything already installed.   DRY_RUN=1 prints instead of executing.
set -euo pipefail

TERRAFORM_VERSION="${TERRAFORM_VERSION:-1.10.5}"
DRY_RUN="${DRY_RUN:-0}"

say() { printf '%s\n' "$*"; }
run() { if [ "$DRY_RUN" = "1" ]; then say "   [dry-run] $*"; else say "   \$ $*"; eval "$@"; fi; }
have() { command -v "$1" >/dev/null 2>&1; }
SUDO=""; [ "$(id -u)" -ne 0 ] && SUDO="sudo"

OS="$(uname -s)"; ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in x86_64 | amd64) TF_ARCH=amd64; AWS_ARCH=x86_64 ;; aarch64 | arm64) TF_ARCH=arm64; AWS_ARCH=aarch64 ;; *) say "Unsupported CPU: $ARCH_RAW"; exit 1 ;; esac

say "🧰 Installing prerequisites on $OS/$ARCH_RAW"

install_mac() {
  if ! have brew; then
    say "Homebrew is required on macOS. Install it from https://brew.sh then re-run 'make prereqs'."
    say "(You also need Xcode command line tools: xcode-select --install)"
    exit 1
  fi
  have aws       || run "brew install awscli"
  have terraform || run "brew tap hashicorp/tap && brew install hashicorp/tap/terraform"
  have node      || run "brew install node"
  have jq        || run "brew install jq"
  have session-manager-plugin || run "brew install --cask session-manager-plugin"
}

install_linux_common() { # terraform + aws cli from official downloads (distro packages are too old)
  if ! have aws; then
    run "tmp=\$(mktemp -d) && curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-$AWS_ARCH.zip -o \$tmp/awscli.zip && unzip -q \$tmp/awscli.zip -d \$tmp && $SUDO \$tmp/aws/install && rm -rf \$tmp"
  fi
  if ! have terraform; then
    run "tmp=\$(mktemp -d) && curl -fsSL https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${TF_ARCH}.zip -o \$tmp/tf.zip && unzip -q \$tmp/tf.zip -d \$tmp && $SUDO install -m 0755 \$tmp/terraform /usr/local/bin/terraform && rm -rf \$tmp"
  fi
}

SSM_DEB_ARCH="ubuntu_64bit"; SSM_RPM_ARCH="linux_64bit"
[ "$TF_ARCH" = "arm64" ] && { SSM_DEB_ARCH="ubuntu_arm64"; SSM_RPM_ARCH="linux_arm64"; }
SSM_URL="https://s3.amazonaws.com/session-manager-downloads/plugin/latest"

node_ok() { have node && [ "$(node -p 'process.versions.node.split(".")[0]')" -ge 18 ]; }

install_apt() {
  run "$SUDO apt-get update -y"
  run "$SUDO apt-get install -y curl unzip jq git make openssh-client netcat-openbsd ca-certificates"
  install_linux_common
  have session-manager-plugin || run "tmp=\$(mktemp -d) && curl -fsSL $SSM_URL/$SSM_DEB_ARCH/session-manager-plugin.deb -o \$tmp/ssm.deb && $SUDO dpkg -i \$tmp/ssm.deb && rm -rf \$tmp"
  if ! node_ok; then
    run "curl -fsSL https://deb.nodesource.com/setup_lts.x | $SUDO -E bash - && $SUDO apt-get install -y nodejs"
  fi
}

install_dnf() {
  run "$SUDO dnf install -y curl unzip jq git make openssh-clients nmap-ncat"
  install_linux_common
  have session-manager-plugin || run "$SUDO dnf install -y $SSM_URL/$SSM_RPM_ARCH/session-manager-plugin.rpm"
  if ! node_ok; then run "$SUDO dnf install -y nodejs npm"; fi
}

case "$OS" in
  Darwin) install_mac ;;
  Linux)
    if have apt-get; then install_apt
    elif have dnf; then install_dnf
    else say "Unsupported Linux distro. Install manually: AWS CLI v2, Terraform, Node.js 18+, jq, git, make."; exit 1; fi ;;
  *) say "Unsupported OS '$OS'. On Windows use WSL2 (see README)."; exit 1 ;;
esac

[ "$DRY_RUN" = "1" ] && { say "Dry run complete."; exit 0; }

say ""
say "📋 Versions"
aws --version
terraform version | head -1
node --version
jq --version
say "✅ Prerequisites ready. Next: put your .env in place and run: make check"
