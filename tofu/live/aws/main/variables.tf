variable "aws_region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short name used as a prefix for all resources (VPC, cluster, tags)."
  type        = string
  default     = "demo"
}

variable "cluster_name" {
  description = "EKS cluster name. Leave null to use \"<project_name>-cluster\". Changing it on an existing cluster destroys and recreates the cluster."
  type        = string
  default     = null

  validation {
    condition     = var.cluster_name == null || can(regex("^[0-9A-Za-z][A-Za-z0-9_-]{0,99}$", var.cluster_name))
    error_message = "cluster_name must be 1-100 characters: letters, digits, hyphens, underscores, starting with a letter or digit."
  }
}

variable "environment" {
  description = "Environment tag (e.g. dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "tags" {
  description = "Extra tags applied to all resources."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# What to create — each component is a toggle (both off by default), all in
# one state per stack. Each component also picks its own network.
# ---------------------------------------------------------------------------

variable "create_eks" {
  description = "Whether this stack creates the EKS cluster. Off by default; cluster stacks set it to true in their tfvars."
  type        = bool
  default     = false
}

variable "create_instance" {
  description = "Whether this stack creates an EC2 instance. See the instance_* variables below and README \"Choosing what a stack creates\"."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# EKS network: its own VPC (eks_create_vpc = true), or an existing one —
# looked up by eks_vpc_name, or given as eks_existing_* IDs
# ---------------------------------------------------------------------------

variable "eks_create_vpc" {
  description = "Create a VPC for the EKS cluster (settings below). Set false to use an existing VPC via eks_vpc_name or eks_existing_vpc_id."
  type        = bool
  default     = true
}

variable "eks_vpc_name" {
  description = "Name tag of an existing VPC for the cluster (eks_create_vpc = false). Its subnets are picked by Name tag: *private* for nodes, *public* for the control plane."
  type        = string
  default     = null

  validation {
    condition     = !var.create_eks || var.eks_create_vpc || var.eks_vpc_name != null || var.eks_existing_vpc_id != null
    error_message = "With create_eks = true and eks_create_vpc = false, set eks_vpc_name or eks_existing_vpc_id."
  }
}

variable "eks_existing_vpc_id" {
  description = "Existing VPC ID for the cluster (eks_create_vpc = false). Takes precedence over eks_vpc_name; needs eks_existing_private_subnet_ids."
  type        = string
  default     = null
}

variable "eks_existing_private_subnet_ids" {
  description = "Private subnet IDs for node groups + add-ons, with eks_existing_vpc_id."
  type        = list(string)
  default     = []

  validation {
    condition     = var.eks_existing_vpc_id == null || length(var.eks_existing_private_subnet_ids) > 0
    error_message = "eks_existing_private_subnet_ids must be set together with eks_existing_vpc_id."
  }
}

variable "eks_existing_public_subnet_ids" {
  description = "Public subnet IDs for the cluster's control-plane ENIs, with eks_existing_vpc_id."
  type        = list(string)
  default     = []
}

variable "existing_public_subnet_name_patterns" {
  description = "Name-tag patterns (wildcards allowed) that identify public subnets when a VPC is looked up by eks_vpc_name / instance_vpc_name."
  type        = list(string)
  default     = ["*public*"]
}

variable "existing_private_subnet_name_patterns" {
  description = "Name-tag patterns (wildcards allowed) that identify private subnets when a VPC is looked up by eks_vpc_name."
  type        = list(string)
  default     = ["*private*"]
}

# The VPC created for EKS (eks_create_vpc = true):

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones to spread subnets across."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets, one per AZ."
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets, one per AZ."
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
}

variable "enable_nat_gateway" {
  description = "Whether to create NAT gateway(s) so private subnets get outbound internet access."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "If true, use a single shared NAT gateway for all private subnets (cheaper, less resilient). Ignored if enable_nat_gateway is false."
  type        = bool
  default     = true
}

variable "one_nat_gateway_per_az" {
  description = "If true, create one NAT gateway per AZ (most resilient, most expensive). Overrides single_nat_gateway when true."
  type        = bool
  default     = false
}

variable "enable_s3_gateway_endpoint" {
  description = "Whether to create an S3 gateway VPC endpoint so traffic to S3 (e.g. ECR image layers, app data) stays on the AWS network instead of routing through the NAT gateway."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# EKS
# ---------------------------------------------------------------------------

variable "cluster_version" {
  description = "Kubernetes version for the EKS cluster. Check `aws eks describe-addon-versions` / the EKS release calendar for the current newest supported version."
  type        = string
  default     = "1.36"
}

variable "cluster_endpoint_public_access" {
  description = "Whether the EKS API server endpoint is reachable from outside the VPC."
  type        = bool
  default     = true
}

variable "cluster_endpoint_private_access" {
  description = "Whether the EKS API server endpoint is reachable from inside the VPC."
  type        = bool
  default     = true
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the EKS API server's public endpoint (kubectl, helm, OpenTofu). Only applies when public access is enabled. Nodes and pods use the private endpoint, so they don't need to be listed."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = length(var.cluster_endpoint_public_access_cidrs) > 0 && alltrue([for c in var.cluster_endpoint_public_access_cidrs : can(cidrhost(c, 0))])
    error_message = "cluster_endpoint_public_access_cidrs must be a non-empty list of valid CIDRs, e.g. [\"203.0.113.10/32\"]."
  }
}

variable "eks_managed_node_groups" {
  description = "Map of EKS managed node group definitions."
  type = map(object({
    instance_types = list(string)
    capacity_type  = string
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size      = optional(number, 50)
    labels         = optional(map(string), {})
  }))
  default = {
    default = {
      instance_types = ["t3.medium"]
      capacity_type  = "ON_DEMAND"
      min_size       = 1
      max_size       = 3
      desired_size   = 2
      disk_size      = 50
      labels         = {}
    }
  }
}

# ---------------------------------------------------------------------------
# Add-ons
# ---------------------------------------------------------------------------

variable "enable_eks_pod_identity" {
  description = "Whether to install the eks-pod-identity-agent EKS addon. Required by enable_ebs_csi_driver and enable_aws_load_balancer_controller (and any other Pod Identity-based addon) — only turn this off if none of them are enabled."
  type        = bool
  default     = true
}

variable "eks_pod_identity_addon_version" {
  description = "Specific eks-pod-identity-agent addon version to pin. Leave null to use the most recent version compatible with cluster_version."
  type        = string
  default     = null
}

variable "enable_metrics_server" {
  description = "Whether to install metrics-server (via Helm) for kubectl top and Horizontal Pod Autoscaler support."
  type        = bool
  default     = true
}

variable "metrics_server_chart_version" {
  description = "Specific metrics-server Helm chart version to pin. Leave null to install the latest chart version."
  type        = string
  default     = null
}

variable "enable_ebs_csi_driver" {
  description = "Whether to install the aws-ebs-csi-driver EKS addon (needed for dynamically provisioned EBS-backed PersistentVolumes)."
  type        = bool
  default     = true
}

variable "ebs_csi_driver_kms_key_arns" {
  description = "KMS key ARNs the EBS CSI driver is allowed to use for encrypted volumes. Leave empty to rely on the default aws/ebs key."
  type        = list(string)
  default     = []
}

variable "enable_aws_load_balancer_controller" {
  description = "Whether to install the AWS Load Balancer Controller (via Helm) for provisioning ALBs/NLBs from Ingress/Service objects."
  type        = bool
  default     = true
}

variable "aws_load_balancer_controller_chart_version" {
  description = "Specific aws-load-balancer-controller Helm chart version to pin. Leave null to install the latest chart version."
  type        = string
  default     = null
}

# ---------------------------------------------------------------------------
# EC2 instance (create_instance = true)
# ---------------------------------------------------------------------------

variable "instance_use_eks_vpc" {
  description = "Put the instance in this stack's EKS VPC (first public subnet). Needs create_eks = true; overrides instance_create_vpc."
  type        = bool
  default     = false

  validation {
    condition     = !var.instance_use_eks_vpc || var.create_eks
    error_message = "instance_use_eks_vpc = true needs create_eks = true (there's no EKS VPC otherwise). Use instance_vpc_name to pick another stack's VPC."
  }
}

variable "instance_create_vpc" {
  description = "Create a public-only VPC (no NAT) just for the instance. Set false to use an existing VPC via instance_vpc_name or instance_existing_vpc_id."
  type        = bool
  default     = true
}

variable "instance_vpc_name" {
  description = "Name tag of an existing VPC for the instance (instance_create_vpc = false) — e.g. another stack's \"<project>-vpc\". The instance goes in its first subnet tagged Name=*public*, unless instance_subnet_id is set."
  type        = string
  default     = null

  validation {
    condition     = !var.create_instance || var.instance_use_eks_vpc || var.instance_create_vpc || var.instance_vpc_name != null || var.instance_existing_vpc_id != null
    error_message = "With create_instance = true and instance_create_vpc = false, set instance_vpc_name, or instance_existing_vpc_id + instance_subnet_id."
  }
}

variable "instance_existing_vpc_id" {
  description = "Existing VPC ID for the instance (instance_create_vpc = false). Takes precedence over instance_vpc_name; needs instance_subnet_id."
  type        = string
  default     = null
}

variable "instance_subnet_id" {
  description = "Subnet for the instance. Overrides the default pick (first public subnet). Required with instance_existing_vpc_id. For public access it must route 0.0.0.0/0 to an internet gateway."
  type        = string
  default     = null

  validation {
    condition     = var.instance_existing_vpc_id == null || var.instance_subnet_id != null
    error_message = "instance_subnet_id must be set together with instance_existing_vpc_id."
  }
}

variable "instance_vpc_cidr" {
  description = "CIDR for the instance's own VPC (instance_create_vpc = true)."
  type        = string
  default     = "10.50.0.0/16"
}

variable "instance_availability_zones" {
  description = "AZs for the instance VPC's public subnets (instance_create_vpc = true). The instance goes in the first one."
  type        = list(string)
  default     = ["us-east-1a"]
}

variable "instance_public_subnet_cidrs" {
  description = "Public subnet CIDRs for the instance's own VPC, one per AZ (instance_create_vpc = true)."
  type        = list(string)
  default     = ["10.50.0.0/24"]
}

variable "instance_type" {
  description = "EC2 instance type. Graviton types (t4g, ...) get an arm64 AMI automatically."
  type        = string
  default     = "t3.micro"
}

variable "instance_os" {
  description = "\"al2023\" (Amazon Linux 2023, user ec2-user) or \"ubuntu-24.04\" (user ubuntu)."
  type        = string
  default     = "al2023"
}

variable "instance_root_volume_size_gb" {
  description = "Instance root volume size in GB."
  type        = number
  default     = 20
}

variable "instance_associate_public_ip" {
  description = "Give the instance a public IPv4 address."
  type        = bool
  default     = true
}

variable "instance_create_eip" {
  description = "Attach an Elastic IP so the instance's public IP survives stop/start."
  type        = bool
  default     = false
}

variable "instance_allowed_source_ranges" {
  description = "CIDRs allowed to reach instance_ingress_ports — your public IP as a /32 (`curl -4 ifconfig.me`). Empty = no inbound access (use SSM)."
  type        = list(string)
  default     = []
}

variable "instance_ingress_ports" {
  description = "TCP ports opened to instance_allowed_source_ranges (22 for SSH; add e.g. 80/443 for a web server)."
  type        = list(number)
  default     = [22]
}

variable "instance_ssh_public_key_path" {
  description = "Path to a local SSH public key to install on the instance. Null = no key pair (connect via SSM only)."
  type        = string
  default     = null
}

variable "instance_enable_ssm" {
  description = "Allow `aws ssm start-session` access to the instance (IAM role with AmazonSSMManagedInstanceCore)."
  type        = bool
  default     = true
}

variable "instance_user_data_path" {
  description = "Path to a cloud-init script/cloud-config run on the instance's first boot. Null = none."
  type        = string
  default     = null
}
