# Private GCS bucket for app backups (e.g. OpenTodo's daily archives), with
# the VM's service account allowed to add and read objects but not delete
# them. The VM reaches it with its own identity via the metadata server —
# no keys anywhere.
module "backup_bucket" {
  count  = var.create_backup_bucket ? 1 : 0
  source = "../../../modules/gcp/storage-bucket"

  project_id = var.project_id
  name       = coalesce(var.backup_bucket_name, "${var.project_id}-${var.project_name}-backup")
  location   = var.region

  versioning                = true
  retention_days            = var.backup_retention_days
  noncurrent_retention_days = 7

  iam = {
    "roles/storage.objectCreator" = ["serviceAccount:${module.instance.service_account_email}"]
    "roles/storage.objectViewer"  = ["serviceAccount:${module.instance.service_account_email}"]
  }

  labels = local.labels

  depends_on = [google_project_service.this]
}

# Dailo ("This server's bucket" backups, k8s/apps/dailo) rewrites its weekly
# Markdown file every day, and overwriting needs delete. Object User, but only
# under dailo/ (IAM condition): everything else in the bucket stays add/read.
resource "google_storage_bucket_iam_member" "dailo_backups" {
  count = var.create_backup_bucket ? 1 : 0

  bucket = module.backup_bucket[0].name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${module.instance.service_account_email}"

  condition {
    title       = "dailo-prefix-only"
    description = "Dailo backups: objects under dailo/ only"
    expression  = "resource.name.startsWith(\"projects/_/buckets/${module.backup_bucket[0].name}/objects/dailo/\")"
  }
}
