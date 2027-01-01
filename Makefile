# Defaults — override with ENGINEER=<id> on the command line
ENGINEER ?= demo
AWS_REGION ?= eu-west-2
AZURE_LOCATION ?= uksouth
RECORDS ?= records

TF_A := terraform/project-a-aws
TF_B_SHARED := terraform/project-b-azure-shared
TF_B := terraform/project-b-azure-engineer
TF_BOOT_AWS := terraform/bootstrap/aws
TF_BOOT_AZURE := terraform/bootstrap/azure

# Keep pipefail so `terraform … | tee` still fails the Make target on plan/apply errors
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

.PHONY: help bootstrap-aws bootstrap-azure \
	init-a plan-a apply-a destroy-a \
	init-b-shared apply-b-shared b-shared-env b-shared-env-fish \
	init-b plan-b apply-b destroy-b seed-landing-b b-notebooks \
	fmt validate seed-data stage-app lint

TF_B_ENGINEER_TFVARS := $(TF_B)/terraform.tfvars

help:
	@echo "SAR sandbox Makefile"
	@echo ""
	@echo "  ENGINEER=$(ENGINEER)  AWS_REGION=$(AWS_REGION)  AZURE_LOCATION=$(AZURE_LOCATION)"
	@echo "  RECORDS=$(RECORDS)   (local plan/apply/output artifacts; gitignored)"
	@echo ""
	@echo "Bootstrap:"
	@echo "  make bootstrap-aws          Create S3 remote state (+ write $(RECORDS)/)"
	@echo "  make bootstrap-azure        Create Azure storage remote state (+ write $(RECORDS)/)"
	@echo ""
	@echo "Project A (AWS):"
	@echo "  make init-a ENGINEER=alex"
	@echo "  make plan-a ENGINEER=alex"
	@echo "  make apply-a ENGINEER=alex"
	@echo "  make destroy-a ENGINEER=alex"
	@echo ""
	@echo "Project B (Azure / Databricks):"
	@echo "  make apply-b-shared"
	@echo "  make b-shared-env          Print export METASTORE_ID=... (bash)"
	@echo "  make b-shared-env-fish     Print set -x METASTORE_ID=... (fish)"
	@echo "  make plan-b ENGINEER=alex"
	@echo "  make apply-b ENGINEER=alex"
	@echo "  make seed-landing-b ENGINEER=alex   Upload seed-data/out to landing/raw/ (CLI fallback)"
	@echo "  make b-notebooks ENGINEER=alex   Import starter notebooks to /Shared/sar-<id>/notebooks"
	@echo ""
	@echo "Utilities:"
	@echo "  make fmt | validate | lint | seed-data | stage-app"
	@echo "  (Docker is installed/used on the Project A EC2 host, not required locally)"

# ---------------------------------------------------------------------------
# Bootstrap
# ---------------------------------------------------------------------------

bootstrap-aws:
	@mkdir -p $(RECORDS)
	cd $(TF_BOOT_AWS) && terraform init
	cd $(TF_BOOT_AWS) && terraform apply -auto-approve -no-color \
		| tee $(CURDIR)/$(RECORDS)/bootstrap-aws.apply.log
	cd $(TF_BOOT_AWS) && terraform output -no-color \
		| tee $(CURDIR)/$(RECORDS)/bootstrap-aws.outputs.txt
	cd $(TF_BOOT_AWS) && terraform output -json \
		> $(CURDIR)/$(RECORDS)/bootstrap-aws.outputs.json
	@echo "Recorded bootstrap AWS outputs in $(RECORDS)/bootstrap-aws.outputs.*"

bootstrap-azure:
	@mkdir -p $(RECORDS)
	cd $(TF_BOOT_AZURE) && terraform init
	cd $(TF_BOOT_AZURE) && terraform apply -auto-approve -no-color \
		| tee $(CURDIR)/$(RECORDS)/bootstrap-azure.apply.log
	cd $(TF_BOOT_AZURE) && terraform output -no-color \
		| tee $(CURDIR)/$(RECORDS)/bootstrap-azure.outputs.txt
	cd $(TF_BOOT_AZURE) && terraform output -json \
		> $(CURDIR)/$(RECORDS)/bootstrap-azure.outputs.json
	@echo "Recorded bootstrap Azure outputs in $(RECORDS)/bootstrap-azure.outputs.*"

# ---------------------------------------------------------------------------
# Project A — per-engineer workspace
# ---------------------------------------------------------------------------

init-a:
	cd $(TF_A) && terraform init
	cd $(TF_A) && (terraform workspace select $(ENGINEER) 2>/dev/null || terraform workspace new $(ENGINEER))

plan-a: init-a
	@mkdir -p $(RECORDS)
	cd $(TF_A) && terraform plan -no-color \
		-var="engineer_id=$(ENGINEER)" \
		-var="aws_region=$(AWS_REGION)" \
		-out=$(CURDIR)/$(RECORDS)/project-a-$(ENGINEER).tfplan \
		| tee $(CURDIR)/$(RECORDS)/project-a-$(ENGINEER).plan.txt
	@echo "Recorded plan in $(RECORDS)/project-a-$(ENGINEER).plan.txt (+ .tfplan)"

apply-a: init-a
	@mkdir -p $(RECORDS)
	cd $(TF_A) && terraform apply -auto-approve -no-color \
		-var="engineer_id=$(ENGINEER)" \
		-var="aws_region=$(AWS_REGION)" \
		| tee $(CURDIR)/$(RECORDS)/project-a-$(ENGINEER).apply.log
	cd $(TF_A) && terraform output -no-color \
		| tee $(CURDIR)/$(RECORDS)/project-a-$(ENGINEER).outputs.txt
	cd $(TF_A) && terraform output -json \
		> $(CURDIR)/$(RECORDS)/project-a-$(ENGINEER).outputs.json
	@echo "Recorded outputs in $(RECORDS)/project-a-$(ENGINEER).outputs.*"

destroy-a: init-a
	@mkdir -p $(RECORDS)
	cd $(TF_A) && terraform destroy -auto-approve -no-color \
		-var="engineer_id=$(ENGINEER)" \
		-var="aws_region=$(AWS_REGION)" \
		| tee $(CURDIR)/$(RECORDS)/project-a-$(ENGINEER).destroy.log

# ---------------------------------------------------------------------------
# Project B — shared (once) + per-engineer
# ---------------------------------------------------------------------------

init-b-shared:
	cd $(TF_B_SHARED) && terraform init

apply-b-shared: init-b-shared
	@mkdir -p $(RECORDS)
	cd $(TF_B_SHARED) && terraform apply -auto-approve -no-color \
		-var="location=$(AZURE_LOCATION)" \
		| tee $(CURDIR)/$(RECORDS)/project-b-shared.apply.log
	cd $(TF_B_SHARED) && terraform output -no-color \
		| tee $(CURDIR)/$(RECORDS)/project-b-shared.outputs.txt
	cd $(TF_B_SHARED) && terraform output -json \
		> $(CURDIR)/$(RECORDS)/project-b-shared.outputs.json
	@echo "Recorded shared outputs in $(RECORDS)/project-b-shared.outputs.*"

b-shared-env: init-b-shared
	@echo "# Paste these exports into your shell (from project-b-azure-shared outputs):"
	@cd $(TF_B_SHARED) && \
	 METASTORE=$$(terraform output -raw metastore_id 2>/dev/null) && \
	 AC=$$(terraform output -raw access_connector_id 2>/dev/null) && \
	 ACP=$$(terraform output -raw access_connector_principal_id 2>/dev/null) && \
	 test -n "$$METASTORE" && test -n "$$AC" && test -n "$$ACP" || \
	   (echo "ERROR: shared outputs missing — run make apply-b-shared first" >&2; exit 1) && \
	 printf 'export METASTORE_ID=%q\nexport ACCESS_CONNECTOR_ID=%q\nexport ACCESS_CONNECTOR_PRINCIPAL_ID=%q\n' \
	   "$$METASTORE" "$$AC" "$$ACP"

b-shared-env-fish: init-b-shared
	@echo "# Paste or source in fish (from project-b-azure-shared outputs):"
	@cd $(TF_B_SHARED) && \
	 METASTORE=$$(terraform output -raw metastore_id 2>/dev/null) && \
	 AC=$$(terraform output -raw access_connector_id 2>/dev/null) && \
	 ACP=$$(terraform output -raw access_connector_principal_id 2>/dev/null) && \
	 test -n "$$METASTORE" && test -n "$$AC" && test -n "$$ACP" || \
	   (echo "ERROR: shared outputs missing — run make apply-b-shared first" >&2; exit 1) && \
	 printf 'set -x METASTORE_ID %q\nset -x ACCESS_CONNECTOR_ID %q\nset -x ACCESS_CONNECTOR_PRINCIPAL_ID %q\n' \
	   "$$METASTORE" "$$AC" "$$ACP"

# Preflight: engineer terraform.tfvars must exist with a real databricks_account_id
check-b-engineer-tfvars:
	@test -f "$(TF_B_ENGINEER_TFVARS)" || \
	  (echo "Missing $(TF_B_ENGINEER_TFVARS) — copy from example.tfvars and set databricks_account_id" >&2; exit 1)
	@grep -qE '^databricks_account_id[[:space:]]*=' "$(TF_B_ENGINEER_TFVARS)" || \
	  (echo "$(TF_B_ENGINEER_TFVARS) must set databricks_account_id" >&2; exit 1)
	@if grep -qE 'REPLACE_DATABRICKS_ACCOUNT_ID|00000000-0000-0000-0000-000000000000' "$(TF_B_ENGINEER_TFVARS)"; then \
	  echo "Set a real databricks_account_id in $(TF_B_ENGINEER_TFVARS) (not placeholder)" >&2; exit 1; \
	fi
	@grep -qE '^budget_alert_email[[:space:]]*=' "$(TF_B_ENGINEER_TFVARS)" || \
	  (echo "$(TF_B_ENGINEER_TFVARS) must set budget_alert_email (required cost guardrail)" >&2; exit 1)
	@if grep -qE 'REPLACE_BUDGET_ALERT_EMAIL|^budget_alert_email[[:space:]]*=[[:space:]]*""' "$(TF_B_ENGINEER_TFVARS)"; then \
	  echo "Set a real budget_alert_email in $(TF_B_ENGINEER_TFVARS) (not placeholder/empty)" >&2; exit 1; \
	fi

init-b:
	cd $(TF_B) && terraform init
	cd $(TF_B) && (terraform workspace select $(ENGINEER) 2>/dev/null || terraform workspace new $(ENGINEER))

plan-b: init-b check-b-engineer-tfvars
	@test -n "$(METASTORE_ID)" || (echo "Set METASTORE_ID=... ACCESS_CONNECTOR_ID=... ACCESS_CONNECTOR_PRINCIPAL_ID=... from shared outputs"; exit 1)
	@mkdir -p $(RECORDS)
	cd $(TF_B) && terraform plan -no-color \
		-var="engineer_id=$(ENGINEER)" \
		-var="location=$(AZURE_LOCATION)" \
		-var="metastore_id=$(METASTORE_ID)" \
		-var="access_connector_id=$(ACCESS_CONNECTOR_ID)" \
		-var="access_connector_principal_id=$(ACCESS_CONNECTOR_PRINCIPAL_ID)" \
		-out=$(CURDIR)/$(RECORDS)/project-b-$(ENGINEER).tfplan \
		| tee $(CURDIR)/$(RECORDS)/project-b-$(ENGINEER).plan.txt
	@echo "Recorded plan in $(RECORDS)/project-b-$(ENGINEER).plan.txt (+ .tfplan)"

apply-b: init-b check-b-engineer-tfvars
	@test -n "$(METASTORE_ID)" || (echo "Set METASTORE_ID=... ACCESS_CONNECTOR_ID=... ACCESS_CONNECTOR_PRINCIPAL_ID=... from shared outputs"; exit 1)
	@mkdir -p $(RECORDS)
	cd $(TF_B) && terraform apply -auto-approve -no-color \
		-var="engineer_id=$(ENGINEER)" \
		-var="location=$(AZURE_LOCATION)" \
		-var="metastore_id=$(METASTORE_ID)" \
		-var="access_connector_id=$(ACCESS_CONNECTOR_ID)" \
		-var="access_connector_principal_id=$(ACCESS_CONNECTOR_PRINCIPAL_ID)" \
		| tee $(CURDIR)/$(RECORDS)/project-b-$(ENGINEER).apply.log
	cd $(TF_B) && terraform output -no-color \
		| tee $(CURDIR)/$(RECORDS)/project-b-$(ENGINEER).outputs.txt
	cd $(TF_B) && terraform output -json \
		> $(CURDIR)/$(RECORDS)/project-b-$(ENGINEER).outputs.json
	@echo "Recorded outputs in $(RECORDS)/project-b-$(ENGINEER).outputs.*"

destroy-b: init-b
	@test -n "$(METASTORE_ID)" || (echo "Set METASTORE_ID=... ACCESS_CONNECTOR_ID=... ACCESS_CONNECTOR_PRINCIPAL_ID=... from shared outputs"; exit 1)
	@mkdir -p $(RECORDS)
	cd $(TF_B) && terraform destroy -auto-approve -no-color \
		-var="engineer_id=$(ENGINEER)" \
		-var="location=$(AZURE_LOCATION)" \
		-var="metastore_id=$(METASTORE_ID)" \
		-var="access_connector_id=$(ACCESS_CONNECTOR_ID)" \
		-var="access_connector_principal_id=$(ACCESS_CONNECTOR_PRINCIPAL_ID)" \
		| tee $(CURDIR)/$(RECORDS)/project-b-$(ENGINEER).destroy.log

seed-landing-b: init-b
	bash scripts/project-b-upload-seed.sh $(ENGINEER)

# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------

fmt:
	terraform fmt -recursive terraform/

validate:
	@for d in $(TF_BOOT_AWS) $(TF_BOOT_AZURE) $(TF_A) $(TF_B_SHARED) $(TF_B); do \
		echo "==> validating $$d"; \
		(cd $$d && terraform init -backend=false -input=false >/dev/null && terraform validate) || exit 1; \
	done

lint:
	@command -v tflint >/dev/null && tflint --recursive terraform/ || echo "tflint not installed — skip"
	@command -v checkov >/dev/null && checkov -d terraform/ --framework terraform --quiet || echo "checkov not installed — skip"

seed-data:
	python3 seed-data/generator/generate.py --out seed-data/out --seed 42

# Import Project B starter notebooks into the Databricks workspace (azure-cli auth).
# Requires: DATABRICKS_HOST set (or resolved from terraform output) and databricks CLI.
b-notebooks:
	@command -v databricks >/dev/null || (echo "databricks CLI required" >&2; exit 1)
	@WS_URL="$${DATABRICKS_HOST:-}"; \
	if [[ -z "$$WS_URL" ]]; then \
	  WS_URL="$$(cd $(TF_B) && terraform workspace select $(ENGINEER) >/dev/null 2>&1; terraform output -raw databricks_workspace_url 2>/dev/null || true)"; \
	fi; \
	if [[ -z "$$WS_URL" ]]; then echo "Set DATABRICKS_HOST or run apply-b first" >&2; exit 1; fi; \
	export DATABRICKS_HOST="$${WS_URL}"; \
	export DATABRICKS_AUTH_TYPE="$${DATABRICKS_AUTH_TYPE:-azure-cli}"; \
	DEST="/Shared/sar-$(ENGINEER)/notebooks"; \
	echo "Importing notebooks to $${DEST} (host=$${DATABRICKS_HOST})"; \
	databricks workspace mkdirs "$${DEST}"; \
	databricks workspace import-dir project-deployments/project-b/notebooks "$${DEST}" --overwrite

# Optional manual stage (Terraform also stages via data.external during plan/apply)
stage-app:
	bash scripts/stage-app-artifact.sh terraform/project-a-aws/.build/app-artifact
