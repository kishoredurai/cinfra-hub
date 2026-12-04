# Private, versioned GCS bucket with optional age-based retention, plus
# bucket-level IAM grants. Meant for backups: grant writers
# roles/storage.objectCreator + objectViewer (add/read, but not delete), so
# a compromised client can't wipe existing backups.

resource "google_storage_bucket" "this" {
  project  = var.project_id
  name     = var.name
  location = var.location

  storage_class               = var.storage_class
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.force_destroy

  versioning {
    enabled = var.versioning
  }

  # Delete objects once they're older than retention_days.
  dynamic "lifecycle_rule" {
    for_each = var.retention_days == null ? [] : [var.retention_days]

    content {
      condition {
        age = lifecycle_rule.value
      }
      action {
        type = "Delete"
      }
    }
  }

  # Overwritten/deleted objects stay recoverable for this many days.
  dynamic "lifecycle_rule" {
    for_each = var.versioning && var.noncurrent_retention_days != null ? [var.noncurrent_retention_days] : []

    content {
      condition {
        days_since_noncurrent_time = lifecycle_rule.value
      }
      action {
        type = "Delete"
      }
    }
  }

  labels = var.labels
}

resource "google_storage_bucket_iam_member" "this" {
  for_each = {
    for b in flatten([
      for role, members in var.iam : [for m in members : { role = role, member = m }]
    ]) : "${b.role} ${b.member}" => b
  }

  bucket = google_storage_bucket.this.name
  role   = each.value.role
  member = each.value.member
}
