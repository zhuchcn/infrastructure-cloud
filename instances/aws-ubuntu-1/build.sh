#!/usr/bin/env bash
set -euo pipefail

# Build and apply Terraform for AWS Ubuntu-1 instance
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TFVARS_FILE="$SCRIPT_DIR/terraform.tfvars"

echo "AWS Ubuntu-1 Instance - Terraform Setup"
echo "========================================"
echo ""

# Check if terraform.tfvars exists
if [[ ! -f "$TFVARS_FILE" ]]; then
    echo "Error: terraform.tfvars not found!"
    echo "Please copy terraform.tfvars.example to terraform.tfvars and fill in your values:"
    echo "  cp $SCRIPT_DIR/terraform.tfvars.example $TFVARS_FILE"
    echo "  vim $TFVARS_FILE"
    exit 1
fi

export TF_IN_AUTOMATION=1

# Change to script directory
cd "$SCRIPT_DIR"

# Initialize Terraform
echo "Initializing Terraform in $SCRIPT_DIR"
terraform init

# Validate configuration
echo ""
echo "Validating Terraform configuration..."
terraform validate

# Format configuration
echo ""
echo "Formatting Terraform files..."
terraform fmt

# Show plan
echo ""
echo "Planning Terraform using $TFVARS_FILE"
terraform plan -var-file="$TFVARS_FILE" "$@"

# Ask for confirmation
echo ""
read -r -p "Apply Terraform using $TFVARS_FILE? (y/N) " yn
case "$yn" in
  [Yy]*)
    echo ""
    echo "Applying Terraform configuration..."
    terraform apply -var-file="$TFVARS_FILE" -auto-approve "$@"

    echo ""
    echo "========================================"
    echo "Instance created successfully!"
    echo "========================================"
    echo ""
    echo "To connect to your instance:"
    terraform output ssh_command
    echo ""
    echo "Note: You may need to wait a few minutes for userdata script to complete."
    echo "Check the log: ssh ubuntu@<ip> 'tail -f /var/log/userdata-script.log'"
    ;;
  *)
    echo "Apply cancelled."
    exit 0
    ;;
esac
