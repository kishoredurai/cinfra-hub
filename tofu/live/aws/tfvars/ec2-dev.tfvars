# Instance-only stack on live/aws/main: one EC2 instance in its own small
# public VPC, no EKS. See README.md "Choosing what a stack creates".

aws_region   = "us-east-1"
project_name = "ec2-dev"
environment  = "dev"

# What to create.
create_eks      = false
create_instance = true

# Network for the instance — pick one:
#   own VPC (default):        instance_create_vpc = true
#   another stack's VPC:      instance_create_vpc = false
#                             instance_vpc_name   = "vault-vpc"   # its Name tag
#   this stack's EKS VPC:     instance_use_eks_vpc = true         # needs create_eks = true
#   explicit IDs:             instance_create_vpc = false
#                             instance_existing_vpc_id = "vpc-..."
#                             instance_subnet_id       = "subnet-..."
instance_create_vpc          = true
instance_vpc_cidr            = "10.50.0.0/16"
instance_availability_zones  = ["us-east-1a"]
instance_public_subnet_cidrs = ["10.50.0.0/24"]

instance_type                = "t3.micro"
instance_os                  = "al2023" # or "ubuntu-24.04"
instance_root_volume_size_gb = 20
instance_associate_public_ip = true
instance_create_eip          = false # true = public IP survives stop/start

# Only your IP can reach these ports (`curl -4 ifconfig.me` → "<ip>/32").
instance_allowed_source_ranges = ["103.184.107.79/32"]
instance_ingress_ports         = [22]

instance_ssh_public_key_path = "~/.ssh/personal.pub" # null = SSM-only access
instance_enable_ssm          = true
