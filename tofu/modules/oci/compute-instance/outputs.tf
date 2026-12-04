output "instance_id" {
  value = oci_core_instance.this.id
}

output "public_ip" {
  description = "Public IP of the instance."
  value       = oci_core_instance.this.public_ip
}

output "private_ip" {
  value = oci_core_instance.this.private_ip
}

output "image_id" {
  value = local.image_id
}

output "ssh_user" {
  description = "Default login user for the image's OS."
  value       = startswith(var.image_operating_system, "Canonical Ubuntu") ? "ubuntu" : "opc"
}
