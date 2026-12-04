#!/usr/bin/env bash
# Creates the GCS bucket that holds OpenTofu remote state for live/gcp/main
# (the gcs backend locks state natively), then prints the values for
# ../backend/<name>.hcl.
#
# Safe to re-run: if the bucket already exists it is left as is
# (versioning is still re-applied).
#
# Usage:
#   ./create-state-bucket.sh <project-id> [bucket-name] [location]
#
# Auth comes from gcloud (`gcloud auth login`).
set -euo pipefail

project="${1:?usage: $0 <project-id> [bucket-name] [location]}"
bucket="${2:-kishore-tofu-state-gcp}"
location="${3:-US}"

if gcloud storage buckets describe "gs://$bucket" --project "$project" >/dev/null 2>&1; then
  echo "Bucket 'gs://$bucket' already exists — leaving it as is."
else
  # Private: uniform bucket-level access + public access prevention.
  gcloud storage buckets create "gs://$bucket" \
    --project "$project" \
    --location "$location" \
    --uniform-bucket-level-access \
    --public-access-prevention
  echo "Created bucket 'gs://$bucket' in $location."
fi

# Versioned, so earlier state versions stay recoverable.
gcloud storage buckets update "gs://$bucket" --project "$project" \
  --versioning \
  --update-labels purpose=tofu-remote-state,managed-by=gcloud

cat <<OUT

Put these in ../backend/<name>.hcl:
  bucket = "$bucket"
  prefix = "instances/<name>"   # unique per stack
OUT
