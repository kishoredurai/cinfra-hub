module "network" {
  source = "../../../modules/oci/network"

  compartment_id     = var.compartment_id
  name               = "${var.project_name}-vcn"
  dns_label          = replace(lower(var.project_name), "/[^a-z0-9]/", "")
  vcn_cidr           = var.vcn_cidr
  public_subnet_cidr = var.public_subnet_cidr

  allowed_source_ranges = var.allowed_source_ranges
  ingress_ports         = var.ingress_ports

  freeform_tags = local.freeform_tags
}
