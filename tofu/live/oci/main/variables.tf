variable "region" {
  description = "OCI region — must be your tenancy's home region for Always Free."
  type        = string
}

variable "oci_config_profile" {
  description = "Profile in ~/.oci/config to authenticate with."
  type        = string
  default     = "DEFAULT"
}

variable "oci_auth" {
  description = "How the oci provider authenticates: \"ApiKey\" (API signing key in the profile) or \"SecurityToken\" (session from `oci session authenticate`)."
  type        = string
  default     = "ApiKey"

  validation {
    condition     = contains(["ApiKey", "SecurityToken"], var.oci_auth)
    error_message = "oci_auth must be \"ApiKey\" or \"SecurityToken\"."
  }
}

variable "tenancy_ocid" {
  description = "Tenancy OCID."
  type        = string
}

variable "compartment_id" {
  description = "OCID of the compartment to deploy into (the tenancy OCID for the root compartment)."
  type        = string
}

variable "project_name" {
  description = "Short name used as a prefix for all resources (VCN, VM, tags). Letters and numbers only keeps the VCN DNS label valid."
  type        = string
  default     = "demo"
}

variable "environment" {
  description = "Environment tag (e.g. dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "freeform_tags" {
  description = "Extra freeform tags applied to all resources."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

variable "vcn_cidr" {
  description = "CIDR block for the VCN."
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet."
  type        = string
  default     = "10.20.0.0/24"
}

variable "allowed_source_ranges" {
  description = "CIDRs allowed to reach the instance on ingress_ports — your public IP as a /32 (find it with `curl -4 ifconfig.me`)."
  type        = list(string)
}

variable "ingress_ports" {
  description = "TCP ports opened to allowed_source_ranges (22 for SSH; add e.g. 80/443 if you run a web server)."
  type        = list(number)
  default     = [22]
}

# ---------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------

variable "availability_domain_number" {
  description = "Availability domain to launch in (1-based). Try another if A1 reports \"Out of host capacity\"."
  type        = number
  default     = 1
}

variable "shape" {
  description = "Instance shape. Always Free: VM.Standard.A1.Flex or VM.Standard.E2.1.Micro."
  type        = string
  default     = "VM.Standard.A1.Flex"
}

variable "ocpus" {
  description = "OCPUs (Flex shapes only). Always Free A1 total per tenancy: 2."
  type        = number
  default     = 1
}

variable "memory_in_gbs" {
  description = "Memory in GB (Flex shapes only). Always Free A1 total per tenancy: 12."
  type        = number
  default     = 6
}

variable "boot_volume_size_gb" {
  description = "Boot volume size in GB (47-200 for Always Free)."
  type        = number
  default     = 50
}

variable "enforce_free_tier" {
  description = "Fail at plan time if the instance would fall outside Always Free limits."
  type        = bool
  default     = true
}

variable "image_operating_system" {
  description = "OS for the newest matching platform image, e.g. \"Canonical Ubuntu\" or \"Oracle Linux\"."
  type        = string
  default     = "Canonical Ubuntu"
}

variable "image_operating_system_version" {
  description = "OS version, e.g. \"24.04\" (Ubuntu) or \"9\" (Oracle Linux)."
  type        = string
  default     = "24.04"
}

variable "ssh_public_key_path" {
  description = "Path to the local SSH public key to install on the VM."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}
