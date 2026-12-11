
project_id   = "gemini-poc-468205" # your GCP project ID
region       = "us-central1"
zone         = "us-central1-a"
project_name = "gemini"
environment  = "dev"

subnet_cidr = "10.10.0.0/24"

# Web ports from anywhere.
allowed_source_ranges = ["0.0.0.0/0"]
ingress_ports         = ["22", "80", "443"]

# SSH only from my IP (its own rule). This network uses a different
# outbound IP per protocol (SSH .84, web .82, DNS .81) — the address SSH
# actually uses is what the VM sees: ssh <vm> 'echo ${SSH_CLIENT%% *}'
ssh_source_ranges = ["103.184.107.64/27"] # this network rotates its outbound IP within .64–.95 (seen: .72 .77 .79 .81 .82 .84)

# 2 vCPU / 8 GB RAM, 250 GB disk, latest Ubuntu LTS (26.04). Not free tier
# (that's e2-micro + 30 GB pd-standard only).
machine_type = "e2-standard-4"
image        = "ubuntu-os-cloud/ubuntu-2604-lts-amd64"
disk_size_gb = 250
disk_type    = "pd-balanced" # pd-standard is ~60% cheaper but slower

# Keep the 250 GB disk if the instance is deleted or replaced (console or
# OpenTofu). `tofu destroy` still deletes it.
boot_disk_auto_delete = false

# Plain SSH with your own key (no gcloud needed). Set enable_os_login =
# true to use `gcloud compute ssh` with your Google identity instead.
enable_os_login     = false
ssh_user            = "kishore"
ssh_public_key_path = "~/.ssh/personal.pub"

# Backups: private bucket the VM can write to (OpenTodo archives are synced
# there daily by a k3s CronJob). Objects older than 30 days are deleted.
create_backup_bucket  = true
backup_retention_days = 30
