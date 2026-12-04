# APIs this stack needs. disable_on_destroy = false so tearing down this
# stack never switches an API off for anything else in the project.
resource "google_project_service" "this" {
  for_each = toset([
    "compute.googleapis.com",
    "iam.googleapis.com",
    "storage.googleapis.com",
  ])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
