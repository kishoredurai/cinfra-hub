# State is kept locally, in live/gcp/main/terraform.tfstate (gitignored, so
# back it up yourself — losing it means OpenTofu no longer knows about the
# VM/network it created). No GCS bucket needed.
#
# To move to GCS later: run ../scripts/create-state-bucket.sh, change this
# to `backend "gcs" {}`, fill in ../backend/gemini.hcl, and run
#   tofu init -migrate-state -backend-config=../backend/gemini.hcl
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}
