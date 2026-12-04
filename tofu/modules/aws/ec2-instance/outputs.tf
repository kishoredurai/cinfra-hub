output "instance_id" {
  value = aws_instance.this.id
}

output "public_ip" {
  description = "Public IP (the Elastic IP when create_eip = true)."
  value       = var.create_eip ? aws_eip.this[0].public_ip : aws_instance.this.public_ip
}

output "private_ip" {
  value = aws_instance.this.private_ip
}

output "security_group_id" {
  value = aws_security_group.this.id
}

output "ami_id" {
  value = aws_instance.this.ami
}

output "ssh_user" {
  description = "Default login user for the OS."
  value       = local.ssh_user
}
