#!/usr/bin/env bash
# Creates the S3 bucket that holds OpenTofu remote state for live/aws/main
# (state + native S3 locking via use_lockfile), then prints the values for
# ../backend/<cluster>.hcl.
#
# Safe to re-run: if the bucket already exists it is left as is (versioning
# and the public access block are still re-applied).
#
# Usage:
#   ./create-state-bucket.sh [bucket-name] [region]
#
# Auth comes from the AWS CLI (AWS_PROFILE, env vars, SSO, ...).
set -euo pipefail

bucket="${1:-kishore-state}"
region="${2:-us-east-1}"

if aws s3api head-bucket --bucket "$bucket" >/dev/null 2>&1; then
  echo "Bucket '$bucket' already exists — leaving it as is."
else
  # us-east-1 is the one region that rejects a LocationConstraint.
  if [[ "$region" == "us-east-1" ]]; then
    aws s3api create-bucket --bucket "$bucket" --region "$region" >/dev/null
  else
    aws s3api create-bucket --bucket "$bucket" --region "$region" \
      --create-bucket-configuration "LocationConstraint=$region" >/dev/null
  fi
  aws s3api put-bucket-tagging --bucket "$bucket" \
    --tagging 'TagSet=[{Key=Purpose,Value=tofu-remote-state},{Key=ManagedBy,Value=aws-cli}]'
  echo "Created bucket '$bucket' in $region."
fi

# Versioned (earlier state versions stay recoverable) and fully private.
aws s3api put-bucket-versioning --bucket "$bucket" \
  --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$bucket" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

cat <<OUT

Put these in ../backend/<cluster>.hcl:
  bucket       = "$bucket"
  region       = "$region"
  use_lockfile = true
OUT
