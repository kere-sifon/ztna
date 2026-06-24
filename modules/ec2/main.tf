# ── AMI ───────────────────────────────────────────────────────────────────────
data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# ── IAM: Subnet Router (SSM access for debugging) ─────────────────────────────
resource "aws_iam_role" "subnet_router" {
  name        = "${var.lab_name}-subnet-router-role"
  description = "Allows the subnet router EC2 instance to be managed via SSM"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "ec2.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.lab_name}-subnet-router-role"
    Lab  = var.lab_name
  }
}

resource "aws_iam_role_policy_attachment" "subnet_router_ssm" {
  role       = aws_iam_role.subnet_router.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "subnet_router" {
  name = "${var.lab_name}-subnet-router-profile"
  role = aws_iam_role.subnet_router.name
}

# ── IAM: Jump Host (SSM Session Manager — keyless access) ─────────────────────
resource "aws_iam_role" "jump_host" {
  name        = "${var.lab_name}-jump-host-role"
  description = "Allows the air-gapped jump host to be managed via SSM Session Manager"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "ec2.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.lab_name}-jump-host-role"
    Lab  = var.lab_name
  }
}

resource "aws_iam_role_policy_attachment" "jump_host_ssm" {
  role       = aws_iam_role.jump_host.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "jump_host" {
  name = "${var.lab_name}-jump-host-profile"
  role = aws_iam_role.jump_host.name
}

# ── Tailscale Key Tracker ─────────────────────────────────────────────────────
# The subnet router's pre-auth key is non-reusable: once consumed by the first
# instance it cannot be reused. This tracker mirrors the current key value, and
# the subnet router instance uses `replace_triggered_by` against it so that
# whenever the tailscale_tailnet_key is recreated (new key value), the instance
# is automatically replaced and re-registers with the fresh key.
#
# NOTE: The reverse direction (regenerate the key when the instance is replaced)
# is intentionally NOT wired, because the instance's user_data consumes the key
# value, so a key->instance->key dependency would be a cycle. Rotate by
# replacing the key (see the -replace command in the README); the instance
# follows automatically.
resource "terraform_data" "subnet_router_key_tracker" {
  input = var.tailscale_auth_key
}

# ── EC2: Tailscale Subnet Router ──────────────────────────────────────────────
resource "aws_instance" "subnet_router" {
  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.subnet_router_sg_id]
  iam_instance_profile   = aws_iam_instance_profile.subnet_router.name
  key_name               = var.key_pair_name

  # Required for Tailscale subnet routing: the instance must forward packets
  # whose destination is not its own IP address.
  source_dest_check = false

  user_data = templatefile(
    "${path.module}/templates/subnet_router_userdata.sh.tpl",
    {
      tailscale_auth_key  = var.tailscale_auth_key
      private_subnet_cidr = var.private_subnet_cidr
    }
  )

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Recreate this instance whenever the Tailscale pre-auth key is regenerated,
  # so the new instance always boots with a fresh, unconsumed key.
  lifecycle {
    replace_triggered_by = [terraform_data.subnet_router_key_tracker]
  }

  tags = {
    Name = "${var.lab_name}-subnet-router"
    Lab  = var.lab_name
    Role = "subnet-router"
  }
}

# ── EC2: Air-Gapped RDL Jump Host ─────────────────────────────────────────────
resource "aws_instance" "jump_host" {
  ami                         = data.aws_ami.amazon_linux_2.id
  instance_type               = var.instance_type
  subnet_id                   = var.private_subnet_id
  vpc_security_group_ids      = [var.jump_host_sg_id]
  associate_public_ip_address = false
  key_name                    = var.key_pair_name
  iam_instance_profile        = aws_iam_instance_profile.jump_host.name

  user_data = file("${path.module}/templates/jump_host_userdata.sh")

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = {
    Name = "${var.lab_name}-jump-host"
    Lab  = var.lab_name
    Role = "jump-host"
  }
}
