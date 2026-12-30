# EC2 from Scratch — run `make` to see what you can do.
SHELL := /bin/bash
.DEFAULT_GOAL := help

# Your private settings (AWS keys + your STUDENT name). Create it with: make setup
-include .env

STUDENT      ?=
REGION       ?= $(or $(AWS_DEFAULT_REGION),us-west-2)
LINUX_TYPE   ?= t3.micro
WINDOWS_TYPE ?= t3.micro
ARCH         ?= x86_64
TF           ?= terraform
# Instance profile that enables Session Manager (docs/SSM.md). Empty (SSM_PROFILE=) = none.
SSM_PROFILE  ?= ec2lab-ssm-profile

PREFIX   := ec2lab-$(STUDENT)
KEY_NAME := $(PREFIX)-key
AMI_PATH := /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-$(ARCH)

export STUDENT REGION LINUX_TYPE WINDOWS_TYPE ARCH PREFIX KEY_NAME SSM_PROFILE
export AWS_DEFAULT_REGION := $(REGION)
# Never mix the lab's static keys with leftovers from your own AWS logins.
unexport AWS_PROFILE AWS_SESSION_TOKEN AWS_SECURITY_TOKEN

TF_VARS = -var student=$(STUDENT) -var region=$(REGION) -var key_name=$(KEY_NAME) \
          -var linux_instance_type=$(LINUX_TYPE) -var windows_instance_type=$(WINDOWS_TYPE) \
          -var architecture=$(ARCH) -var ssm_profile=$(SSM_PROFILE) -var my_cidr=$$(bash $(CURDIR)/scripts/my-ip.sh)

.PHONY: help prereqs verify-env setup check key key-reset quest status \
        tf-plan tf-up tf-down cfn-up cfn-down cdk-synth cdk-up cdk-down \
        verify destroy-all clean-local

help: ## Show this help
	@echo ""; echo "  🚀 EC2 from Scratch   (STUDENT=$(or $(STUDENT),<not set>)  REGION=$(REGION))"; echo ""
	@awk 'BEGIN{FS=":.*## "} /^[a-zA-Z0-9_-]+:.*## /{printf "  \033[36m%-14s\033[0m %s\n",$$1,$$2}' $(MAKEFILE_LIST)
	@echo ""; echo "  Also: info-<m> ssh-<m> rdp-<m> verify-<m>   where <m> is tf, cfn or cdk"; echo "  No open ports needed (Session Manager, see docs/SSM.md): ssm-<m> (shell)  ssh-ssm-<m> (SSH over SSM)  rdp-ssm-<m> (RDP tunnel)"; echo ""

## ---- Setup -----------------------------------------------------------------
prereqs: ## Install AWS CLI, Terraform, Node.js, jq (macOS / Ubuntu / WSL)
	@bash scripts/install-prereqs.sh

verify-env: ## Is this computer or dev container ready? (needs no AWS keys)
	@bash scripts/verify-env.sh

setup: ## Create your private .env from .env.sample  (FROM=<file> to use your instructor's file)
	@bash scripts/setup-env.sh $(if $(FROM),--from $(FROM)) $(if $(FORCE),--force)

check: ## Check tools + that your credentials are the lab ones
	@bash scripts/check.sh

key: ## Create your SSH/Windows key pair (done automatically by *-up)
	@bash scripts/check.sh && bash scripts/key.sh create

key-reset: ## Delete and recreate your key pair (only if you lost the .pem)
	@bash scripts/check.sh && bash scripts/key.sh delete && bash scripts/key.sh create

quest: ## Show your badges
	@bash scripts/quest.sh

status: ## Show everything you currently have running in AWS
	@bash scripts/check.sh && bash scripts/status.sh

## ---- Quest 1: Terraform -----------------------------------------------------
tf-plan: ## Terraform: preview what would be created
	@bash scripts/check.sh terraform && bash scripts/key.sh create
	cd terraform && $(TF) init -input=false && $(TF) plan -input=false $(TF_VARS)

tf-up: ## Terraform: build VPC + Linux + Windows instances
	@bash scripts/check.sh terraform && bash scripts/key.sh create
	cd terraform && $(TF) init -input=false && $(TF) apply -auto-approve -input=false $(TF_VARS)
	@bash scripts/quest.sh award tf-up
	@bash scripts/connect.sh info tf
	@echo "➡️  Next: make verify-tf"

tf-down: ## Terraform: destroy everything Terraform built
	@bash scripts/check.sh terraform
	@if [ -d terraform/.terraform ] || [ -f terraform/terraform.tfstate ]; then \
	   cd terraform && $(TF) init -input=false >/dev/null && $(TF) destroy -auto-approve -input=false $(TF_VARS); \
	 else echo "🟢 Terraform: nothing to destroy"; fi

## ---- Quest 2: CloudFormation (AWS CLI only) -----------------------------------
cfn-up: ## CloudFormation: build VPC + Linux + Windows instances
	@bash scripts/check.sh && bash scripts/key.sh create
	aws cloudformation deploy --stack-name $(PREFIX)-cfn --template-file cloudformation/ec2-lab.yaml \
	  --parameter-overrides Student=$(STUDENT) KeyName=$(KEY_NAME) MyCidr=$$(bash scripts/my-ip.sh) \
	    LinuxInstanceType=$(LINUX_TYPE) WindowsInstanceType=$(WINDOWS_TYPE) LinuxImageId=$(AMI_PATH) SsmProfile=$(SSM_PROFILE) \
	  --tags Lab=ec2-lab Student=$(STUDENT) Method=cloudformation --no-fail-on-empty-changeset
	@bash scripts/quest.sh award cfn-up
	@bash scripts/connect.sh info cfn
	@echo "➡️  Next: make verify-cfn"

cfn-down: ## CloudFormation: delete the stack
	@bash scripts/check.sh
	@if aws cloudformation describe-stacks --stack-name $(PREFIX)-cfn >/dev/null 2>&1; then \
	   aws cloudformation delete-stack --stack-name $(PREFIX)-cfn && \
	   aws cloudformation wait stack-delete-complete --stack-name $(PREFIX)-cfn && echo "🟢 CloudFormation stack deleted"; \
	 else echo "🟢 CloudFormation: nothing to delete"; fi

## ---- Quest 3: CDK ------------------------------------------------------------
cdk-synth: ## CDK: generate the CloudFormation template (no AWS changes)
	@bash scripts/check.sh node
	cd cdk && ([ -d node_modules ] || npm install --no-audit --no-fund) && MY_CIDR=$$(bash ../scripts/my-ip.sh) npx cdk synth --quiet --no-notices

cdk-up: ## CDK: build VPC + Linux + Windows instances
	@bash scripts/check.sh node && bash scripts/key.sh create
	cd cdk && ([ -d node_modules ] || npm install --no-audit --no-fund) && \
	  MY_CIDR=$$(bash ../scripts/my-ip.sh) npx cdk deploy --require-approval never --no-notices --no-version-reporting
	@bash scripts/quest.sh award cdk-up
	@bash scripts/connect.sh info cdk
	@echo "➡️  Next: make verify-cdk"

cdk-down: ## CDK: destroy the CDK stack
	@bash scripts/check.sh node
	@if aws cloudformation describe-stacks --stack-name $(PREFIX)-cdk >/dev/null 2>&1; then \
	   cd cdk && ([ -d node_modules ] || npm install --no-audit --no-fund) && \
	   MY_CIDR=$$(bash ../scripts/my-ip.sh) npx cdk destroy --force --no-notices \
	   || { echo "cdk destroy failed; deleting the stack directly"; aws cloudformation delete-stack --stack-name $(PREFIX)-cdk && aws cloudformation wait stack-delete-complete --stack-name $(PREFIX)-cdk; }; \
	 else echo "🟢 CDK: nothing to destroy"; fi

## ---- Finish line: SSH + RDP ----------------------------------------------------
info-%: ; @bash scripts/check.sh && bash scripts/connect.sh info $*
ssh-%: ; @bash scripts/check.sh && bash scripts/connect.sh ssh $*
rdp-%: ; @bash scripts/check.sh && bash scripts/connect.sh rdp $*
ssm-%: ; @bash scripts/check.sh && bash scripts/connect.sh ssm $*
ssh-ssm-%: ; @bash scripts/check.sh && bash scripts/connect.sh sshproxy $*
rdp-ssm-%: ; @bash scripts/check.sh && bash scripts/connect.sh rdpproxy $*
verify-%: ; @bash scripts/check.sh && bash scripts/connect.sh verify $*

verify: ## Verify SSH + RDP for every method you have deployed
	@bash scripts/check.sh
	@found=0; for m in tf cfn cdk; do \
	   if bash scripts/connect.sh deployed $$m; then found=1; bash scripts/connect.sh verify $$m || exit 1; fi; done; \
	 [ $$found = 1 ] || echo "Nothing deployed yet. Try: make tf-up"

## ---- Cleanup (DO NOT SKIP) ------------------------------------------------------
destroy-all: ## 🧹 Tear down EVERYTHING (all 3 methods, key pair, local state)
	@bash scripts/check.sh terraform node
	@fail=0; \
	 for t in tf-down cfn-down cdk-down; do $(MAKE) --no-print-directory $$t || fail=1; done; \
	 bash scripts/key.sh delete || fail=1; \
	 bash scripts/status.sh --expect-empty || fail=1; \
	 if [ $$fail = 0 ]; then \
	   rm -rf terraform/.terraform terraform/terraform.tfstate* terraform/.terraform.lock.hcl cdk/cdk.out cdk/cdk.context.json .keys; \
	   bash scripts/quest.sh award clean-sweep; echo "🧹 All clean. AWS has nothing of yours left. Great job!"; \
	 else echo "❌ Some resources remain — run 'make destroy-all' again or tell your instructor."; exit 1; fi

clean-local: ## Remove local build junk (node_modules, .terraform). Does NOT touch AWS
	rm -rf cdk/node_modules cdk/cdk.out terraform/.terraform
