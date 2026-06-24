# ── VPC ───────────────────────────────────────────────────────────────────────
module "vpc" {
  source = "./modules/vpc"

  lab_name            = var.lab_name
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
  aws_region          = var.aws_region
}

# ── TAILSCALE ─────────────────────────────────────────────────────────────────
module "tailscale" {
  source = "./modules/tailscale"

  lab_name            = var.lab_name
  private_subnet_cidr = var.private_subnet_cidr
}

# ── EC2 ───────────────────────────────────────────────────────────────────────
module "ec2" {
  source = "./modules/ec2"

  lab_name              = var.lab_name
  aws_region            = var.aws_region
  public_subnet_id      = module.vpc.public_subnet_id
  private_subnet_id     = module.vpc.private_subnet_id
  subnet_router_sg_id   = module.vpc.subnet_router_sg_id
  jump_host_sg_id       = module.vpc.jump_host_sg_id
  tailscale_auth_key    = module.tailscale.provisioning_key
  private_subnet_cidr   = var.private_subnet_cidr
  key_pair_name         = var.key_pair_name
}
