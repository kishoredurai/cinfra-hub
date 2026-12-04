bucket       = "kishore-state"                   # created by ../scripts/create-state-bucket.sh — shared across stacks
key          = "stacks/ec2-dev/terraform.tfstate" # unique per stack
region       = "us-east-1"
encrypt      = true
use_lockfile = true
