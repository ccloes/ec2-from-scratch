# Instructor controls. Run from this folder with your own (admin) AWS credentials:
#   cd admin && make help
SHELL := /bin/bash
.DEFAULT_GOAL := help

-include .env

REGION         ?= $(or $(AWS_DEFAULT_REGION),us-west-2)
EXPIRES_HOURS  ?= 24
INSTANCE_TYPES ?= t3.micro,t3.small,t3a.micro,t2.micro,t4g.micro,t4g.small
export REGION EXPIRES_HOURS INSTANCE_TYPES
export AWS_DEFAULT_REGION := $(REGION)

.PHONY: help setup policy show-policy ssm-role update-students student students quota audit teardown teardown-resources teardown-all nuke

help: ## Show this help
	@echo ""; echo "  🎛️  Instructor console (region $(REGION))"; echo ""
	@awk 'BEGIN{FS=":.*## "} /^[a-zA-Z0-9_-]+:.*## /{printf "  \033[36m%-20s\033[0m %s\n",$$1,$$2}' $(MAKEFILE_LIST)
	@echo ""

setup: ## Create admin/.env from admin/.env.sample (profile, region, expiry)
	@bash setup-env.sh $(if $(FORCE),--force)

show-policy: ## Print both rendered student policies (no AWS changes)
	@bash render-policy.sh student-policy.json; bash render-policy.sh student-ssm-policy.json

policy: ## Create/update the 2 shared student policies; applies to ALL students at once (EXPIRES_HOURS=24)
	@bash create-policy.sh

ssm-role: ## Create the shared SSM instance role/profile students attach to instances (once)
	@bash create-ssm-role.sh

update-students: ## Update EVERY student: republish policies, fix tags, reattach policies (STRICT=--strict removes extras)
	@bash update-students.sh $(STRICT)

student: ## Create a student + API keys:  make student STUDENT=alice   (or STUDENTS="alice bob carol")
	@test -n "$(STUDENT)$(STUDENTS)" || { echo "Usage: make student STUDENT=alice"; exit 1; }
	@for s in $(STUDENT) $(STUDENTS); do bash create-student.sh $$s $(ROTATE); done

students: ## List lab IAM users
	@aws iam list-users --path-prefix /ec2lab/ --query 'Users[].[UserName,CreateDate]' --output table

quota: ## Check account limits for a class:  make quota N=12   (add REQUEST=--request to ask for increases)
	@bash quota.sh $(or $(N),10) $(REQUEST)

audit: ## Everything in the account tagged Lab=ec2-lab right now (and what it costs to leave running)
	@echo "── Tagged resources"; aws resourcegroupstaggingapi get-resources --tag-filters Key=Lab,Values=ec2-lab \
	   --query 'ResourceTagMappingList[].[ResourceARN,Tags[?Key==`Student`]|[0].Value]' --output table
	@echo "── Running lab instances"; aws ec2 describe-instances --filters Name=tag:Lab,Values=ec2-lab Name=instance-state-name,Values=running \
	   --query 'Reservations[].Instances[].[Tags[?Key==`Student`]|[0].Value,Tags[?Key==`Name`]|[0].Value,InstanceType,LaunchTime]' --output table
	@echo "── Lab IAM users"; aws iam list-users --path-prefix /ec2lab/ --query 'Users[].UserName' --output text

teardown: ## One student: resources + IAM user:  make teardown STUDENT=alice
	@test -n "$(STUDENT)" || { echo "Usage: make teardown STUDENT=alice"; exit 1; }
	@bash delete-student.sh $(STUDENT)

teardown-resources: ## One student's AWS resources only (keeps IAM user): make teardown-resources STUDENT=alice
	@test -n "$(STUDENT)" || { echo "Usage: make teardown-resources STUDENT=alice"; exit 1; }
	@bash sweep.sh --student $(STUDENT)

teardown-all: ## Delete ALL students: every tagged resource, every lab IAM user
	@read -p "Delete ALL lab resources and students in $(REGION)? Type yes: " a; [ "$$a" = yes ] || exit 1
	@for u in $$(aws iam list-users --path-prefix /ec2lab/ --query 'Users[].UserName' --output text); do \
	   bash delete-student.sh $${u#ec2lab-student-} || true; done
	@bash sweep.sh --all

nuke: teardown-all ## teardown-all + remove the shared policies and SSM role (account returns to pre-lab state)
	@acct=$$(aws sts get-caller-identity --query Account --output text); \
	 for p in ec2lab-student-policy ec2lab-student-ssm-policy; do \
	   aws iam delete-policy --policy-arn arn:aws:iam::$$acct:policy/ec2lab/$$p >/dev/null 2>&1 && echo "✅ Removed $$p" || true; done
	@bash create-ssm-role.sh --delete
