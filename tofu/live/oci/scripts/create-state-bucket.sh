#!/usr/bin/env bash
# Creates the OCI Object Storage bucket that holds OpenTofu remote state
# for live/oci/main (via the s3 backend + OCI's Amazon S3 Compatibility
# API), then prints the values for ../backend/<name>.hcl.
#
# Safe to re-run: if the bucket already exists it is left as is.
#
# Usage:
#   ./create-state-bucket.sh <compartment-ocid> [bucket-name]
#
# Auth comes from the OCI CLI config. Defaults match tfvars/dev.tfvars
# (session from `oci session authenticate`, profile "oci"); override with
#   OCI_CLI_PROFILE=DEFAULT OCI_CLI_AUTH=api_key ./create-state-bucket.sh ...
set -euo pipefail

compartment_id="${1:?usage: $0 <compartment-ocid> [bucket-name]}"
bucket="${2:-tofu-state}"

export OCI_CLI_PROFILE="${OCI_CLI_PROFILE:-oci}"
export OCI_CLI_AUTH="${OCI_CLI_AUTH:-security_token}"

region="$(oci iam region-subscription list --query 'data[?"is-home-region"]."region-name" | [0]' --raw-output)"
namespace="$(oci os ns get --query data --raw-output)"

if oci os bucket get --namespace "$namespace" --bucket-name "$bucket" >/dev/null 2>&1; then
  echo "Bucket '$bucket' already exists in namespace '$namespace' — leaving it as is."
else
  # Private, versioned (earlier state versions stay recoverable), Standard
  # tier. A few KB of state fits easily in the 20 GB Always Free allowance.
  oci os bucket create \
    --compartment-id "$compartment_id" \
    --namespace "$namespace" \
    --name "$bucket" \
    --public-access-type NoPublicAccess \
    --storage-tier Standard \
    --versioning Enabled \
    --freeform-tags '{"Purpose": "tofu-remote-state", "ManagedBy": "oci-cli"}' \
    >/dev/null
  echo "Created bucket '$bucket' in namespace '$namespace' (home region $region)."
fi

cat <<OUT

Put these in ../backend/<name>.hcl:
  bucket    = "$bucket"
  region    = "$region"
  endpoints = { s3 = "https://$namespace.compat.objectstorage.$region.oci.customer-oci.com" }

The s3 backend also needs a Customer Secret Key (shown only once):
  oci iam customer-secret-key create --user-id <user-ocid> --display-name tofu-state
then export its "id" as AWS_ACCESS_KEY_ID and "key" as AWS_SECRET_ACCESS_KEY.
OUT
