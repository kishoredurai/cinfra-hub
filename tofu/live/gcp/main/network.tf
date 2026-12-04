module "network" {
  source = "../../../modules/gcp/network"

  project_id  = var.project_id
  region      = var.region
  name        = "${var.project_name}-vpc"
  subnet_cidr = var.subnet_cidr

  depends_on = [google_project_service.this]
}
