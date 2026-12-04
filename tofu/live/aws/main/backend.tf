# Every cluster gets fully separate state: bucket, key, region, etc. all
# come from that cluster's own backend file at init time —
#   tofu init -reconfigure -backend-config=../backend/<cluster>.hcl
# (bucket is the same shared state bucket in every cluster's file; key is
# unique per cluster, e.g. "clusters/<cluster>/terraform.tfstate" — see
# backend/vault-cluster.hcl / backend/prod.hcl).
#
# -reconfigure is required whenever you switch which cluster's backend
# file you're pointing at, since the target bucket/key actually changes
# (this isn't OpenTofu workspaces — see README "Running multiple
# clusters").
#
# use_lockfile enables S3-native state locking (OpenTofu >= 1.10) so no
# DynamoDB lock table is needed — the same S3 bucket handles both state
# storage and locking.
terraform {
  backend "s3" {}
}
