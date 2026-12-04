variable "project_id" {
  description = "GCP project to create the network in."
  type        = string
}

variable "region" {
  description = "Region for the subnet."
  type        = string
}

variable "name" {
  description = "Name for the VPC network (the subnet is named <name>-<region>)."
  type        = string
}

variable "subnet_cidr" {
  description = "Primary CIDR range for the subnet."
  type        = string
}
