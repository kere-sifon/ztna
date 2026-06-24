# ── Data ──────────────────────────────────────────────────────────────────────
data "aws_availability_zones" "available" {
  state = "available"
}

# ── VPC ───────────────────────────────────────────────────────────────────────
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.lab_name}-vpc"
    Lab  = var.lab_name
  }
}

# ── Internet Gateway ──────────────────────────────────────────────────────────
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.lab_name}-igw"
    Lab  = var.lab_name
  }
}

# ── Public Subnet (subnet router) ─────────────────────────────────────────────
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.lab_name}-public"
    Lab  = var.lab_name
    Tier = "public"
  }
}

# ── Private Subnet (air-gapped RDL) ──────────────────────────────────────────
resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.this.id
  cidr_block        = var.private_subnet_cidr
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "${var.lab_name}-private-airgap"
    Lab  = var.lab_name
    Tier = "private"
  }
}

# ── Route Tables ──────────────────────────────────────────────────────────────
# Public route table: default route via IGW
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = {
    Name = "${var.lab_name}-rt-public"
    Lab  = var.lab_name
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Private route table: intentionally has NO default route — simulates air-gap.
# Only local VPC traffic is reachable; there is no NAT gateway or IGW route.
# The jump host reaches AWS SSM over 443/TCP via VPC interface endpoints
# (or pre-existing account-level endpoints), never via the public internet.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.lab_name}-rt-private-airgap"
    Lab  = var.lab_name
  }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# ── Security Group: Subnet Router ─────────────────────────────────────────────
# Outbound-only to Tailscale coordination plane (no inbound from internet).
# AWS SGs cannot filter by hostname; ports 443/TCP and 41641/UDP are scoped
# to 0.0.0.0/0 but documented as Tailscale-only traffic.
resource "aws_security_group" "subnet_router" {
  name        = "${var.lab_name}-sg-subnet-router"
  description = "Tailscale subnet router - outbound to Tailscale coordination only, no inbound from internet"
  vpc_id      = aws_vpc.this.id

  # Tailscale coordination: HTTPS to control plane (controlplane.tailscale.com)
  egress {
    description = "Tailscale control plane HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Tailscale WireGuard: direct peer-to-peer and DERP relay UDP
  egress {
    description = "Tailscale WireGuard UDP"
    from_port   = 41641
    to_port     = 41641
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Subnet router must forward packets to the private subnet on behalf of
  # Tailscale peers. This egress rule covers forwarded traffic.
  egress {
    description = "Forward traffic to air-gapped private subnet"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.private_subnet_cidr]
  }

  tags = {
    Name = "${var.lab_name}-sg-subnet-router"
    Lab  = var.lab_name
  }
}

# ── Security Group: Air-Gapped Jump Host ──────────────────────────────────────
# Accepts SSH only from the public subnet (via the subnet router).
# Egress is restricted to 443/TCP only — just enough for the SSM agent to reach
# AWS SSM, EC2Messages, and S3 over VPC interface endpoints (or pre-existing
# account-level endpoints). There is no NAT/IGW route on the private subnet, so
# this traffic never leaves the VPC and there is no inbound path from the internet.
resource "aws_security_group" "jump_host" {
  name        = "${var.lab_name}-sg-jump-host"
  description = "Air-gapped RDL jump host - SSH inbound from public subnet only, 443 egress for SSM"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "SSH from public subnet (subnet router) only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.public_subnet_cidr]
  }

  # HTTPS egress for SSM Session Manager (ssm, ssmmessages, ec2messages, S3)
  # reached over VPC interface endpoints (or pre-existing account-level
  # endpoints). Constrained to 443/TCP. Note: the private route table has no
  # default route, so this rule cannot reach the public internet regardless of
  # CIDR — the air-gap is enforced at the routing layer, not the SG.
  egress {
    description = "HTTPS egress for SSM via VPC endpoints"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.lab_name}-sg-jump-host"
    Lab  = var.lab_name
  }
}

# ── Security Group: SSM VPC Endpoints ─────────────────────────────────────────
# Interface endpoints terminate as ENIs in the private subnet. This SG permits
# only 443/TCP inbound from the jump host SG, so the SSM agent on the jump host
# can reach the endpoints while nothing else in the VPC can.
resource "aws_security_group" "ssm_endpoints" {
  name        = "${var.lab_name}-sg-ssm-endpoints"
  description = "SSM interface endpoints - 443 inbound from jump host SG only"
  vpc_id      = aws_vpc.this.id

  ingress {
    description     = "HTTPS from jump host for SSM"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.jump_host.id]
  }

  tags = {
    Name = "${var.lab_name}-sg-ssm-endpoints"
    Lab  = var.lab_name
  }
}

# ── SSM VPC Interface Endpoints ───────────────────────────────────────────────
# Provide private connectivity to AWS Systems Manager so the jump host's SSM
# agent works with no IGW, no NAT, and no public internet route. private_dns
# is enabled so the standard SSM endpoint hostnames resolve to these ENIs.
resource "aws_vpc_endpoint" "ssm" {
  for_each = toset([
    "ssm",
    "ssmmessages",
    "ec2messages",
  ])

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${var.aws_region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private.id]
  security_group_ids  = [aws_security_group.ssm_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.lab_name}-vpce-${each.key}"
    Lab  = var.lab_name
  }
}
