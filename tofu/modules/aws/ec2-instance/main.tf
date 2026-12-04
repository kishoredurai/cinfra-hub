# One EC2 instance in a given subnet, with its own security group (only
# allowed_source_ranges can reach ingress_ports), IMDSv2 enforced, an
# encrypted gp3 root volume, and an optional SSM Session Manager role so
# you can get a shell without opening SSH at all.

locals {
  # Pick the AMI architecture the instance type actually supports.
  arch = contains(data.aws_ec2_instance_type.this.supported_architectures, "arm64") ? "arm64" : "x86_64"

  ami_ssm_parameter = {
    "al2023"       = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-${local.arch}"
    "ubuntu-24.04" = "/aws/service/canonical/ubuntu/server/24.04/stable/current/${local.arch == "arm64" ? "arm64" : "amd64"}/hvm/ebs-gp3/ami-id"
  }

  ami_id   = var.ami_id != null ? var.ami_id : data.aws_ssm_parameter.ami[0].insecure_value
  ssh_user = var.os == "ubuntu-24.04" ? "ubuntu" : "ec2-user"

  ingress = {
    for pair in setproduct(var.allowed_source_ranges, var.ingress_ports) :
    "${pair[0]}-${pair[1]}" => { cidr = pair[0], port = pair[1] }
  }
}

data "aws_ec2_instance_type" "this" {
  instance_type = var.instance_type
}

# Latest AMI for the chosen OS, from AWS's public SSM parameters.
data "aws_ssm_parameter" "ami" {
  count = var.ami_id == null ? 1 : 0
  name  = local.ami_ssm_parameter[var.os]
}

data "aws_subnet" "this" {
  id = var.subnet_id
}

# ---------------------------------------------------------------------------
# Security group
# ---------------------------------------------------------------------------

resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "Access to ${var.name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-sg" })

  lifecycle {
    precondition {
      condition     = data.aws_subnet.this.vpc_id == var.vpc_id
      error_message = "subnet_id ${var.subnet_id} is in VPC ${data.aws_subnet.this.vpc_id}, not vpc_id ${var.vpc_id}."
    }
  }
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = local.ingress

  security_group_id = aws_security_group.this.id
  description       = "tcp/${each.value.port} from ${each.value.cidr}"
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port

  tags = var.tags
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  description       = "All outbound"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"

  tags = var.tags
}

# ---------------------------------------------------------------------------
# SSH key + SSM role
# ---------------------------------------------------------------------------

resource "aws_key_pair" "this" {
  count = var.ssh_public_key == null ? 0 : 1

  key_name   = "${var.name}-key"
  public_key = trimspace(var.ssh_public_key)

  tags = var.tags
}

data "aws_iam_policy_document" "assume_ec2" {
  count = var.enable_ssm ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  count = var.enable_ssm ? 1 : 0

  name               = "${var.name}-instance"
  assume_role_policy = data.aws_iam_policy_document.assume_ec2[0].json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  count = var.enable_ssm ? 1 : 0

  role       = aws_iam_role.this[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "this" {
  count = var.enable_ssm ? 1 : 0

  name = "${var.name}-instance"
  role = aws_iam_role.this[0].name

  tags = var.tags
}

# ---------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------

resource "aws_instance" "this" {
  ami                         = local.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.this.id]
  associate_public_ip_address = var.associate_public_ip
  key_name                    = one(aws_key_pair.this[*].key_name)
  iam_instance_profile        = one(aws_iam_instance_profile.this[*].name)
  user_data                   = var.user_data
  user_data_replace_on_change = false

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # lets containers on the host reach IMDS
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size_gb
    encrypted   = true

    tags = merge(var.tags, { Name = "${var.name}-root" })
  }

  tags = merge(var.tags, { Name = var.name })

  lifecycle {
    # A newer AMI being published must not replace a running instance.
    ignore_changes = [ami]
  }
}

# Optional fixed public IP that survives stop/start (an auto-assigned
# public IP changes every time the instance stops).
resource "aws_eip" "this" {
  count = var.create_eip ? 1 : 0

  domain   = "vpc"
  instance = aws_instance.this.id

  tags = merge(var.tags, { Name = "${var.name}-eip" })
}
