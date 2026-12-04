output "instance_id" {
  value = module.instance.instance_id
}

output "public_ip" {
  description = "Public IP of the VM."
  value       = module.instance.public_ip
}

output "private_ip" {
  value = module.instance.private_ip
}

output "ssh_command" {
  description = "Command to connect from your machine."
  value       = "ssh -i ${trimsuffix(pathexpand(var.ssh_public_key_path), ".pub")} ${module.instance.ssh_user}@${module.instance.public_ip}"
}
