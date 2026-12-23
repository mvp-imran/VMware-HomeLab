#!/usr/bin/env bash
# One-Click VMware Home Lab Deployer (Linux / macOS Terraform Wrapper)
# Usage:
#   ./deploy-homelab.sh              # Interactive plan + apply
#   ./deploy-homelab.sh --auto       # Unattended apply
#   ./deploy-homelab.sh --destroy    # Tear down lab cleanly

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/terraform"
INPUT_FILE="admin-inputs.tfvars"
MODE="apply"
AUTO_FLAG=""

for arg in "$@"; do
  case "$arg" in
    --auto)    AUTO_FLAG="-auto-approve" ;;
    --destroy) MODE="destroy" ;;
  esac
done

echo "=================================================================="
echo "  VMware-HomeLab | One-Click Terraform Deployer (SuperComputer)"
echo "=================================================================="

if ! command -v terraform >/dev/null 2>&1; then
  echo "[ERROR] Terraform CLI not found. Install from https://developer.hashicorp.com/terraform/install"
  exit 1
fi

if [[ ! -f "${TF_DIR}/${INPUT_FILE}" ]]; then
  echo "[ACTION REQUIRED] Admin input file missing: ${TF_DIR}/${INPUT_FILE}"
  echo "Run: cp ${TF_DIR}/admin-inputs.tfvars.example ${TF_DIR}/${INPUT_FILE}"
  exit 1
fi

cd "${TF_DIR}"
echo "[1/3] Initializing Terraform..."
terraform init -upgrade

echo "[2/3] Validating Terraform stack..."
terraform validate

echo "[3/3] Running terraform ${MODE}..."
terraform "${MODE}" -var-file="${INPUT_FILE}" ${AUTO_FLAG}
