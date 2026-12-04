variable "compartment_id" {
  description = "OCID of the compartment to create the network in."
  type        = string
}

variable "name" {
  description = "Display name for the VCN; prefixes the gateway, route table, security list, and subnet."
  type        = string
}

variable "dns_label" {
  description = "DNS label for the VCN (letters and numbers only, starting with a letter, max 15 chars)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{0,14}$", var.dns_label))
    error_message = "dns_label must be lowercase alphanumeric, start with a letter, and be at most 15 characters."
  }
}

variable "vcn_cidr" {
  description = "CIDR block for the VCN."
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet (must be inside vcn_cidr)."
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

variable "ingress_ports" {
  description = "TCP ports opened to allowed_source_ranges."
  type        = list(number)
  default     = [22]
}

variable "freeform_tags" {
  description = "Freeform tags applied to every network resource."
  type        = map(string)
  default     = {}
}
