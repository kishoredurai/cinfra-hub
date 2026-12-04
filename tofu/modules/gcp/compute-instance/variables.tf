variable "project_id" {
  description = "GCP project to create the instance in."
  type        = string
}

variable "zone" {
  description = "Zone for the instance (e.g. us-central1-a). The static IP is created in this zone's region."
  type        = string
}

variable "name" {
  description = "Instance name; also prefixes the IP, firewall rule, and service account (truncated to 30 chars)."
  type        = string
}

variable "machine_type" {
  description = "Machine type, e.g. e2-micro, e2-medium."
  type        = string
  default     = "e2-micro"
}

variable "image" {
  description = "Boot image or image family, e.g. debian-cloud/debian-13, ubuntu-os-cloud/ubuntu-2404-lts-amd64."
  type        = string
  default     = "debian-cloud/debian-13"
}

variable "disk_size_gb" {
  description = "Boot disk size in GB."
  type        = number
  default     = 20
}

variable "disk_type" {
  description = "Boot disk type: pd-standard, pd-balanced, or pd-ssd."
  type        = string
  default     = "pd-balanced"
}

variable "boot_disk_auto_delete" {
  description = "Delete the boot disk when the instance is deleted. Default false: the disk (and its data) survives instance deletion/replacement. `tofu destroy` still deletes it, since it's managed here."
  type        = bool
  default     = false
}

variable "network" {
  description = "Self link or ID of the VPC network (for the firewall rule)."
  type        = string
}

variable "subnetwork" {
  description = "Self link or ID of the subnet to attach the instance to."
  type        = string
}

variable "allowed_source_ranges" {
  description = "CIDRs allowed to reach ingress_ports — normally just your own public IP as a /32."
  type        = list(string)

  validation {
    condition     = length(var.allowed_source_ranges) > 0 && alltrue([for c in var.allowed_source_ranges : can(cidrhost(c, 0))])
    error_message = "allowed_source_ranges must be a non-empty list of valid CIDRs, e.g. [\"203.0.113.10/32\"]."
  }
}

variable "ssh_source_ranges" {
  description = "CIDRs allowed to SSH (port 22) via a separate rule — e.g. [\"0.0.0.0/0\"] for SSH from anywhere. Null = port 22 follows allowed_source_ranges like the other ingress_ports."
  type        = list(string)
  default     = null

  validation {
    condition     = var.ssh_source_ranges == null || (length(coalesce(var.ssh_source_ranges, [])) > 0 && alltrue([for c in coalesce(var.ssh_source_ranges, []) : can(cidrhost(c, 0))]))
    error_message = "ssh_source_ranges must be null or a non-empty list of valid CIDRs, e.g. [\"0.0.0.0/0\"]."
  }
}

variable "ingress_ports" {
  description = "TCP ports opened to allowed_source_ranges."
  type        = list(string)
  default     = ["22"]
}

variable "enable_os_login" {
  description = "Use OS Login (connect via `gcloud compute ssh` with your Google identity). When false, ssh_public_key is installed for ssh_user instead."
  type        = bool
  default     = false
}

variable "ssh_user" {
  description = "Linux username created for ssh_public_key (ignored when enable_os_login = true)."
  type        = string
  default     = "admin"
}

variable "ssh_public_key" {
  description = "SSH public key contents for ssh_user (ignored when enable_os_login = true)."
  type        = string
  default     = null
}

variable "labels" {
  description = "Labels applied to the instance (lowercase keys/values)."
  type        = map(string)
  default     = {}
}
