# State is kept locally for now, in live/oci/main/terraform.tfstate
# (gitignored, so back it up yourself — losing it means OpenTofu no
# longer knows about the VM/VCN it created).
#
# To move to OCI Object Storage later: run ../scripts/create-state-bucket.sh, change this to
# `backend "s3" {}`, fill in ../backend/dev.hcl, and run
#   tofu init -migrate-state -backend-config=../backend/dev.hcl
# See README "OCI: Always Free VM".
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}
