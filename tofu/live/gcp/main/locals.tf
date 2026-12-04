locals {
  labels = merge(var.labels, {
    project     = var.project_name
    environment = var.environment
    managed-by  = "opentofu"
  })
}
