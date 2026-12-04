variable "tenancy_ocid" {
  description = "Tenancy OCID (used to list availability domains)."
  type        = string
}

variable "compartment_id" {
  description = "OCID of the compartment to create the instance in."
  type        = string
}

variable "name" {
  description = "Display name for the instance (and its VNIC)."
  type        = string
}

variable "hostname_label" {
  description = "Hostname inside the VCN (lowercase alphanumeric/hyphens, max 63 chars)."
  type        = string
}

variable "availability_domain_number" {
  description = "Which availability domain to use (1-based). Try another if A1 reports \"Out of host capacity\"."
  type        = number
  default     = 1
}

variable "subnet_id" {
  description = "OCID of the (public) subnet to attach the instance to."
  type        = string
}

variable "shape" {
  description = "Instance shape. Always Free: VM.Standard.A1.Flex (Arm) or VM.Standard.E2.1.Micro (AMD)."
  type        = string
  default     = "VM.Standard.A1.Flex"
}

variable "ocpus" {
  description = "OCPUs for Flex shapes (ignored otherwise). Always Free A1 total: 2."
  type        = number
  default     = 1
}

variable "memory_in_gbs" {
  description = "Memory in GB for Flex shapes (ignored otherwise). Always Free A1 total: 12."
  type        = number
  default     = 6
}

variable "boot_volume_size_gb" {
  description = "Boot volume size in GB (min 47; Always Free boot + block total: 200)."
  type        = number
  default     = 50
}

variable "image_id" {
  description = "Image OCID to boot from. Leave null to use the newest image matching image_operating_system / image_operating_system_version for this shape."
  type        = string
  default     = null
}

variable "image_operating_system" {
  description = "OS name as OCI lists it, e.g. \"Canonical Ubuntu\" or \"Oracle Linux\"."
  type        = string
  default     = "Canonical Ubuntu"
}

variable "image_operating_system_version" {
  description = "OS version as OCI lists it, e.g. \"24.04\" (Ubuntu) or \"9\" (Oracle Linux)."
  type        = string
  default     = "24.04"
}

variable "ssh_public_key" {
  description = "SSH public key contents installed for the image's default user (ubuntu on Ubuntu, opc on Oracle Linux)."
  type        = string
}

variable "enforce_free_tier" {
  description = "Fail at plan time if the shape/size would fall outside OCI's Always Free limits."
  type        = bool
  default     = true
}

variable "freeform_tags" {
  description = "Freeform tags applied to the instance."
  type        = map(string)
  default     = {}
}
