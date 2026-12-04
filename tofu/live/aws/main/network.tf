# Each component picks its own network:
#
#   EKS       eks_create_vpc = true   → its own VPC (module.eks_vpc)
#             eks_create_vpc = false  → an existing VPC, found by
#                                       eks_vpc_name or given as eks_existing_* IDs
#
#   Instance  instance_use_eks_vpc = true → the EKS VPC of this stack
#             instance_create_vpc  = true → its own public-only VPC (module.instance_vpc)
#             instance_create_vpc  = false→ an existing VPC, found by
#                                           instance_vpc_name or given as
#                                           instance_existing_vpc_id (+ instance_subnet_id)
#
# Name lookups match the VPC's Name tag, then pick its subnets whose Name
# tag matches existing_public_subnet_name_patterns / ..._private_... —
# "*public*" / "*private*" by default, which is how modules/aws/vpc names them.

# ---------------------------------------------------------------------------
# EKS network
# ---------------------------------------------------------------------------

module "eks_vpc" {
  count  = var.create_eks && var.eks_create_vpc ? 1 : 0
  source = "../../../modules/aws/vpc"

  aws_region   = var.aws_region
  name         = "${var.project_name}-vpc"
  cluster_name = local.cluster_name

  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs

  enable_nat_gateway         = var.enable_nat_gateway
  single_nat_gateway         = var.single_nat_gateway
  one_nat_gateway_per_az     = var.one_nat_gateway_per_az
  enable_s3_gateway_endpoint = var.enable_s3_gateway_endpoint

  tags = local.tags
}

locals {
  eks_lookup = var.create_eks && !var.eks_create_vpc && var.eks_existing_vpc_id == null
}

data "aws_vpc" "eks" {
  count = local.eks_lookup ? 1 : 0

  filter {
    name   = "tag:Name"
    values = [var.eks_vpc_name]
  }
}

data "aws_subnets" "eks_private" {
  count = local.eks_lookup ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.eks[0].id]
  }

  filter {
    name   = "tag:Name"
    values = var.existing_private_subnet_name_patterns
  }

  lifecycle {
    postcondition {
      condition     = length(self.ids) > 0
      error_message = "VPC \"${var.eks_vpc_name}\" has no subnets with a Name tag matching ${jsonencode(var.existing_private_subnet_name_patterns)} for the EKS node groups. Adjust existing_private_subnet_name_patterns, or pass eks_existing_vpc_id / eks_existing_private_subnet_ids."
    }
  }
}

data "aws_subnets" "eks_public" {
  count = local.eks_lookup ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.eks[0].id]
  }

  filter {
    name   = "tag:Name"
    values = var.existing_public_subnet_name_patterns
  }
}

# ---------------------------------------------------------------------------
# Instance network
# ---------------------------------------------------------------------------

# Public-only VPC (no NAT gateway, no private subnets) just for the instance.
module "instance_vpc" {
  count  = var.create_instance && !var.instance_use_eks_vpc && var.instance_create_vpc ? 1 : 0
  source = "../../../modules/aws/vpc"

  aws_region = var.aws_region
  name       = "${var.project_name}-instance-vpc"

  vpc_cidr             = var.instance_vpc_cidr
  availability_zones   = var.instance_availability_zones
  public_subnet_cidrs  = var.instance_public_subnet_cidrs
  private_subnet_cidrs = []

  enable_nat_gateway         = false
  enable_s3_gateway_endpoint = var.enable_s3_gateway_endpoint

  tags = local.tags
}

locals {
  instance_lookup = (var.create_instance && !var.instance_use_eks_vpc && !var.instance_create_vpc
  && var.instance_existing_vpc_id == null)
}

data "aws_vpc" "instance" {
  count = local.instance_lookup ? 1 : 0

  filter {
    name   = "tag:Name"
    values = [var.instance_vpc_name]
  }
}

data "aws_subnets" "instance_public" {
  count = local.instance_lookup && var.instance_subnet_id == null ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.instance[0].id]
  }

  filter {
    name   = "tag:Name"
    values = var.existing_public_subnet_name_patterns
  }

  lifecycle {
    postcondition {
      condition     = length(self.ids) > 0
      error_message = "VPC \"${var.instance_vpc_name}\" has no subnets with a Name tag matching ${jsonencode(var.existing_public_subnet_name_patterns)}. Adjust existing_public_subnet_name_patterns, or set instance_subnet_id."
    }
  }
}
