# NOT USED while live/oci/main/backend.tf uses the local backend. Kept
# for switching state to OCI Object Storage later — see README.
#
# s3 backend → OCI Object Storage (Amazon S3 Compatibility API).
# Fill in bucket/region/endpoint from the output of ../scripts/create-state-bucket.sh.
bucket = "tofu-state"                    # printed by scripts/create-state-bucket.sh
key    = "instances/dev/terraform.tfstate" # unique per stack
region = "CHANGE-ME"                     # your home region, e.g. us-ashburn-1

endpoints = {
  s3 = "https://CHANGE-ME.compat.objectstorage.CHANGE-ME.oci.customer-oci.com" # printed by scripts/create-state-bucket.sh
}

use_path_style = true

# OCI isn't AWS: skip the AWS-only checks (STS, IMDS, region list, account ID).
skip_credentials_validation = true
skip_metadata_api_check     = true
skip_region_validation      = true
skip_requesting_account_id  = true

# Don't send AWS-SDK flexible checksums, which S3-compatible stores often reject.
skip_s3_checksum = true

# Locking is off: S3-native locking relies on conditional writes
# (If-None-Match), which OCI doesn't document for its S3 Compatibility
# API. Don't run two applies against this stack at the same time. See
# README "OCI: Always Free VM" for how to test turning this on.
use_lockfile = false
