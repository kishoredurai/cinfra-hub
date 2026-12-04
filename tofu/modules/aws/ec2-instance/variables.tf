variable "name" {
  description = "Name for the instance; also prefixes the security group, key pair, IAM role, and EIP."
  type        = string
}

variable "vpc_id" {
  description = "VPC to create the security group in (must contain subnet_id)."
  type        = string
}

variable "subnet_id" {
  description = "Subnet to launch the instance in. For public access it must route 0.0.0.0/0 to an internet gateway."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type. Graviton (t4g, m7g, ...) types get an arm64 AMI automatically."
  type        = string
  default     = "t3.micro"
}

variable "os" {
  description = "OS for the AMI lookup: \"al2023\" (Amazon Linux 2023, user ec2-user) or \"ubuntu-24.04\" (user ubuntu). Ignored when ami_id is set."
  type        = string
  default     = "al2023"

  validation {
    condition     = contains(["al2023", "ubuntu-24.04"], var.os)
    error_message = "os must be \"al2023\" or \"ubuntu-24.04\"."
  }
}

variable "ami_id" {
  description = "Explicit AMI ID. Leave null to use the latest AMI for var.os."
  type        = string
  default     = null
}

variable "root_volume_size_gb" {
  description = "Root volume size in GB (gp3, encrypted)."
  type        = number
  default     = 20
}

variable "associate_public_ip" {
  description = "Give the instance a public IPv4 address. Needs a public subnet (route to an internet gateway)."
  type        = bool
  default     = true
}

variable "create_eip" {
  description = "Attach an Elastic IP so the public IP stays the same across stop/start."
  type        = bool
  default     = false
}

variable "allowed_source_ranges" {
  description = "CIDRs allowed to reach ingress_ports — normally just your own public IP as a /32."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.allowed_source_ranges : can(cidrhost(c, 0))])
    error_message = "allowed_source_ranges must contain valid CIDRs, e.g. \"203.0.113.10/32\"."
  }
}

variable "ingress_ports" {
  description = "TCP ports opened to allowed_source_ranges."
  type        = list(number)
  default     = [22]
}

variable "ssh_public_key" {
  description = "SSH public key contents to install for the default user. Leave null to skip the key pair (use SSM Session Manager instead)."
  type        = string
  default     = null
}

variable "enable_ssm" {
  description = "Attach an IAM role with AmazonSSMManagedInstanceCore so you can connect with `aws ssm start-session` (no SSH or open ports needed)."
  type        = bool
  default     = true
}

variable "user_data" {
  description = "Cloud-init user data (script or cloud-config) run on first boot."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
