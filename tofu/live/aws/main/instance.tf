module "instance" {
  count  = var.create_instance ? 1 : 0
  source = "../../../modules/aws/ec2-instance"

  name      = "${var.project_name}-vm"
  vpc_id    = local.instance_vpc_id
  subnet_id = local.instance_subnet_id

  instance_type       = var.instance_type
  os                  = var.instance_os
  root_volume_size_gb = var.instance_root_volume_size_gb
  associate_public_ip = var.instance_associate_public_ip
  create_eip          = var.instance_create_eip

  allowed_source_ranges = var.instance_allowed_source_ranges
  ingress_ports         = var.instance_ingress_ports

  ssh_public_key = var.instance_ssh_public_key_path == null ? null : file(pathexpand(var.instance_ssh_public_key_path))
  enable_ssm     = var.instance_enable_ssm
  user_data      = var.instance_user_data_path == null ? null : file(pathexpand(var.instance_user_data_path))

  tags = local.tags
}
