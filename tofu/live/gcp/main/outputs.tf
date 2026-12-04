output "instance_name" {
  value = module.instance.instance_name
}

output "external_ip" {
  description = "Static public IP of the VM."
  value       = module.instance.external_ip
}

output "internal_ip" {
  value = module.instance.internal_ip
}

output "service_account_email" {
  value = module.instance.service_account_email
}

output "ssh_command" {
  description = "Command to connect from your machine."
  value = (var.enable_os_login
    ? "gcloud compute ssh ${module.instance.instance_name} --zone ${var.zone} --project ${var.project_id}"
    : "ssh -i ${trimsuffix(pathexpand(var.ssh_public_key_path), ".pub")} ${var.ssh_user}@${module.instance.external_ip}"
  )
}

output "boot_disk_name" {
  description = "Boot disk — survives instance deletion unless boot_disk_auto_delete = true."
  value       = module.instance.boot_disk_name
}

output "backup_bucket" {
  description = "gs:// URL of the backup bucket (create_backup_bucket = true)."
  value       = one(module.backup_bucket[*].url)
}
