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
