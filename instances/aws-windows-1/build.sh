#!/usr/bin/env bash
set -euo pipefail

# Build and apply Terraform for this instance folder using terraform.tfvars
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TFVARS_FILE="$SCRIPT_DIR/terraform.tfvars"

if [[ ! -f "$TFVARS_FILE" ]]; then
  echo "Missing $TFVARS_FILE — copy terraform.tfvars.example to terraform.tfvars and edit required values."
  exit 1
fi

export TF_IN_AUTOMATION=1

cd "$SCRIPT_DIR"

echo "Initializing Terraform in $SCRIPT_DIR"
terraform init

echo "Planning Terraform using $TFVARS_FILE"
terraform plan -var-file="$TFVARS_FILE" "$@"

read -r -p "Apply Terraform using $TFVARS_FILE? (y/N) " yn
case "$yn" in
  [Yy]*)
    terraform apply -var-file="$TFVARS_FILE" -auto-approve "$@"
    ;;
  *)
    echo "Aborted by user"
    exit 0
    ;;
esac
