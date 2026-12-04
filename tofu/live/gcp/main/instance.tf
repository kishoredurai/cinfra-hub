module "instance" {
  source = "../../../modules/gcp/compute-instance"

  project_id   = var.project_id
  zone         = var.zone
  name         = "${var.project_name}-vm"
  machine_type = var.machine_type
  image        = var.image
  disk_size_gb = var.disk_size_gb
  disk_type    = var.disk_type

  boot_disk_auto_delete = var.boot_disk_auto_delete

  network    = module.network.network_self_link
  subnetwork = module.network.subnetwork_self_link

  allowed_source_ranges = var.allowed_source_ranges
  ingress_ports         = var.ingress_ports
  ssh_source_ranges     = var.ssh_source_ranges

  enable_os_login = var.enable_os_login
  ssh_user        = var.ssh_user
  ssh_public_key  = var.enable_os_login ? null : file(pathexpand(var.ssh_public_key_path))

  labels = local.labels

  depends_on = [google_project_service.this]
}
