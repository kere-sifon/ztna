variable "lab_name" {
  description = "Prefix applied to every resource in the lab"
  type        = string
}

variable "aws_region" {
  description = "AWS region (used for the AMI data source)"
  type        = string
}

variable "public_subnet_id" {
  description = "Subnet ID for the Tailscale subnet router (public)"
  type        = string
}

variable "private_subnet_id" {
  description = "Subnet ID for the air-gapped jump host (private)"
  type        = string
}

variable "subnet_router_sg_id" {
  description = "Security group ID for the subnet router"
  type        = string
}

variable "jump_host_sg_id" {
  description = "Security group ID for the jump host"
  type        = string
}

variable "tailscale_auth_key" {
  description = "Tailscale pre-authorization key for the subnet router (sensitive)"
  type        = string
  sensitive   = true
}

variable "private_subnet_cidr" {
  description = "CIDR of the air-gapped private subnet (advertised by the subnet router)"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for both instances"
  type        = string
  default     = "t3.micro"
}

variable "key_pair_name" {
  description = "Name of an existing EC2 key pair to attach to both instances (null to omit)"
  type        = string
  default     = null
}
