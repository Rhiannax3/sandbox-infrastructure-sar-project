#!/usr/bin/env bash
# Upload committed seed-data/out to an engineer's landing/raw/ prefix in ADLS.
# Use when landing/raw is missing or Terraform seed blobs are not in state.
#
# Usage (from repo root):
#   bash scripts/project-b-upload-seed.sh alex
#
# Requires: az login, engineer stack applied (storage account + landing container exist).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENGINEER="${1:?Usage: project-b-upload-seed.sh <engineer-id>}"
TF_ENGINEER="${ROOT}/terraform/project-b-azure-engineer"
SEED_SRC="${ROOT}/seed-data/out"

command -v az >/dev/null || { echo "ERROR: az not found" >&2; exit 1; }
az account show >/dev/null || { echo "ERROR: az login required" >&2; exit 1; }

[[ -d "$SEED_SRC" ]] || { echo "ERROR: missing ${SEED_SRC} — run make seed-data" >&2; exit 1; }

file_count="$(find "$SEED_SRC" -type f | wc -l | tr -d ' ')"
if [[ "$file_count" -eq 0 ]]; then
  echo "ERROR: no files under ${SEED_SRC}" >&2
  exit 1
fi

cd "$TF_ENGINEER"
terraform init -input=false >/dev/null 2>&1 || terraform init -input=false
terraform workspace select "$ENGINEER" >/dev/null 2>&1 || {
  echo "ERROR: terraform workspace '${ENGINEER}' not found — run make apply-b first" >&2
  exit 1
}

STORAGE="$(terraform output -raw storage_account_name 2>/dev/null || true)"
RG="$(terraform output -raw resource_group_name 2>/dev/null || true)"

[[ -n "$STORAGE" && "$STORAGE" != "null" ]] || {
  echo "ERROR: storage_account_name output missing — run make apply-b ENGINEER=${ENGINEER}" >&2
  exit 1
}

echo "==> Upload seed data for ${ENGINEER}"
echo "    Storage account: ${STORAGE}"
echo "    Container:       landing"
echo "    Destination:     raw/"
echo "    Source:          ${SEED_SRC} (${file_count} files)"
echo

az storage blob upload-batch \
  --account-name "$STORAGE" \
  --destination landing \
  --destination-path raw \
  --source "$SEED_SRC" \
  --pattern "**/*" \
  --overwrite \
  --auth-mode login \
  -o none

echo "==> Uploaded. Blobs under landing/raw/:"
az storage blob list \
  --account-name "$STORAGE" \
  --container-name landing \
  --prefix raw/ \
  --auth-mode login \
  --query "[].name" \
  -o tsv
