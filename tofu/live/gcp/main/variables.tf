variable "project_id" {
  description = "GCP project to deploy into."
  type        = string
}

variable "region" {
  description = "GCP region for the subnet and static IP."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone for the instance; must be in var.region."
  type        = string
  default     = "us-central1-a"
}

variable "project_name" {
  description = "Short name used as a prefix for all resources (VPC, VM, labels)."
  type        = string
  default     = "demo"
}

variable "environment" {
  description = "Environment label (e.g. dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "labels" {
  description = "Extra labels applied to the instance."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

variable "subnet_cidr" {
  description = "CIDR range for the subnet."
  type        = string
  default     = "10.10.0.0/24"
}

variable "allowed_source_ranges" {
  description = "CIDRs allowed to reach the instance on ingress_ports — your public IP as a /32 (find it with `curl -4 ifconfig.me`)."
  type        = list(string)
}

variable "ingress_ports" {
  description = "TCP ports opened to allowed_source_ranges (22 for SSH; add e.g. 80/443 if you run a web server)."
  type        = list(string)
  default     = ["22"]
}

variable "ssh_source_ranges" {
  description = "CIDRs allowed to SSH (port 22) via a separate firewall rule, e.g. [\"0.0.0.0/0\"]. Null = port 22 follows allowed_source_ranges."
  type        = list(string)
  default     = null
}

# ---------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------

variable "machine_type" {
  description = "Machine type for the VM."
  type        = string
  default     = "e2-micro"
}

variable "image" {
  description = "Boot image or image family."
  type        = string
  default     = "debian-cloud/debian-13"
}

variable "disk_size_gb" {
  description = "Boot disk size in GB."
  type        = number
  default     = 20
}

variable "disk_type" {
  description = "Boot disk type: pd-standard (cheapest; the free-tier type), pd-balanced, or pd-ssd."
  type        = string
  default     = "pd-balanced"

  validation {
    condition     = contains(["pd-standard", "pd-balanced", "pd-ssd"], var.disk_type)
    error_message = "disk_type must be pd-standard, pd-balanced, or pd-ssd."
  }
}

variable "boot_disk_auto_delete" {
  description = "Delete the boot disk when the instance is deleted. False keeps the disk (and its data) if the instance is deleted or replaced."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# SSH access
# ---------------------------------------------------------------------------

variable "enable_os_login" {
  description = "Use OS Login (`gcloud compute ssh`, Google identity) instead of a metadata SSH key. Requires gcloud locally."
  type        = bool
  default     = false
}

variable "ssh_user" {
  description = "Linux username to create for the SSH key (ignored when enable_os_login = true)."
  type        = string
  default     = "admin"
}

variable "ssh_public_key_path" {
  description = "Path to the local SSH public key to install on the VM (ignored when enable_os_login = true)."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}


# ---------------------------------------------------------------------------
# Backup bucket
# ---------------------------------------------------------------------------

variable "create_backup_bucket" {
  description = "Create a private GCS bucket for backups that the VM can write to (add/read, not delete)."
  type        = bool
  default     = false
}

variable "backup_bucket_name" {
  description = "Backup bucket name (globally unique). Null = \"<project_id>-<project_name>-backup\"."
  type        = string
  default     = null
}

variable "backup_retention_days" {
  description = "Delete backups older than this many days. Null = keep forever."
  type        = number
  default     = 30
}

