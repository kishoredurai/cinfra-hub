variable "project_id" {
  description = "GCP project to create the bucket in."
  type        = string
}

variable "name" {
  description = "Globally unique bucket name."
  type        = string
}

variable "location" {
  description = "Bucket location: a region (e.g. us-central1, cheapest next to a VM there) or multi-region (US, EU)."
  type        = string
}

variable "storage_class" {
  description = "STANDARD, NEARLINE, COLDLINE, or ARCHIVE. Colder classes are cheaper to store but have minimum storage durations and retrieval fees."
  type        = string
  default     = "STANDARD"
}

variable "versioning" {
  description = "Keep previous versions of overwritten/deleted objects."
  type        = bool
  default     = true
}

variable "retention_days" {
  description = "Delete objects older than this many days. Null = keep forever."
  type        = number
  default     = null
}

variable "noncurrent_retention_days" {
  description = "With versioning, delete previous (noncurrent) versions after this many days. Null = keep forever."
  type        = number
  default     = 7
}

variable "force_destroy" {
  description = "Allow `tofu destroy` to delete the bucket even if it still contains objects."
  type        = bool
  default     = false
}

variable "iam" {
  description = "Bucket-level IAM: map of role => list of members, e.g. { \"roles/storage.objectViewer\" = [\"serviceAccount:x@p.iam.gserviceaccount.com\"] }."
  type        = map(list(string))
  default     = {}
}

variable "labels" {
  description = "Labels applied to the bucket."
  type        = map(string)
  default     = {}
}
