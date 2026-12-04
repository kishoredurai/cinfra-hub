output "instance_name" {
  value = google_compute_instance.this.name
}

output "instance_id" {
  value = google_compute_instance.this.instance_id
}

output "external_ip" {
  description = "Static public IP of the instance."
  value       = google_compute_address.this.address
}

output "internal_ip" {
  value = google_compute_instance.this.network_interface[0].network_ip
}

output "service_account_email" {
  description = "Service account the VM runs as — grant it IAM roles from the caller if the VM needs GCP API access."
  value       = google_service_account.this.email
}

output "boot_disk_name" {
  description = "Boot disk name — it outlives the instance unless boot_disk_auto_delete = true."
  value       = google_compute_disk.boot.name
}
