# The "laptop" side of the lab: every tool the three quests need, except a Remote Desktop client.
# Your AWS keys are never part of this image. They stay in .env, in your own copy of the repo.
# Keep the Terraform version in step with scripts/install-prereqs.sh.
FROM hashicorp/terraform:1.10.5 AS terraform
FROM node:24-bookworm-slim AS node

FROM ubuntu:24.04

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash-completion ca-certificates curl git groff-base jq less make nano netcat-openbsd openssh-client unzip \
 && rm -rf /var/lib/apt/lists/*

# The official AWS CLI v2 and its Session Manager plugin, for Intel/AMD and ARM (Apple silicon) computers
RUN case "$(uname -m)" in x86_64) ssm=ubuntu_64bit ;; aarch64) ssm=ubuntu_arm64 ;; *) echo "Unsupported CPU: $(uname -m)"; exit 1 ;; esac \
 && curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscli.zip \
 && unzip -q /tmp/awscli.zip -d /tmp \
 && /tmp/aws/install \
 && curl -fsSL "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/$ssm/session-manager-plugin.deb" -o /tmp/ssm.deb \
 && dpkg -i /tmp/ssm.deb \
 && rm -rf /tmp/aws /tmp/awscli.zip /tmp/ssm.deb

# Quest 1: Terraform.  Quest 3: Node.js and npm, for the CDK.
COPY --from=terraform /bin/terraform /usr/local/bin/terraform
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# A normal user, not root. The repo is mounted from your computer, so git must be told to trust it.
RUN userdel -r ubuntu \
 && useradd --create-home --uid 1000 --shell /bin/bash student \
 && git config --system --add safe.directory /workspace

USER student
WORKDIR /workspace
