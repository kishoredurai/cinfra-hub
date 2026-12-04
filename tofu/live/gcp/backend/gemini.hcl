# NOT USED while live/gcp/main/backend.tf uses the local backend. Kept for
# switching state to GCS later — see README "GCP: public VM".
#
bucket = "kishore-tofu-state-gcp" # created by ../scripts/create-state-bucket.sh — shared across stacks
prefix = "instances/gemini"          # unique per stack
