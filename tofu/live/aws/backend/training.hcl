bucket       = "kishore-state" # created by ../scripts/create-state-bucket.sh — shared across clusters
key          = "clusters/training/terraform.tfstate" # unique per cluster
region       = "us-east-1"
encrypt      = true
use_lockfile = true
