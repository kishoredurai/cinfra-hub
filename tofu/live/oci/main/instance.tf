module "instance" {
  source = "../../../modules/oci/compute-instance"

  tenancy_ocid               = var.tenancy_ocid
  compartment_id             = var.compartment_id
  name                       = "${var.project_name}-vm"
  hostname_label             = "${lower(var.project_name)}-vm"
  availability_domain_number = var.availability_domain_number
  subnet_id                  = module.network.public_subnet_id

  shape               = var.shape
  ocpus               = var.ocpus
  memory_in_gbs       = var.memory_in_gbs
  boot_volume_size_gb = var.boot_volume_size_gb
  enforce_free_tier   = var.enforce_free_tier

  image_operating_system         = var.image_operating_system
  image_operating_system_version = var.image_operating_system_version

  ssh_public_key = file(pathexpand(var.ssh_public_key_path))

  freeform_tags = local.freeform_tags
}
