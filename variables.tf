variable "lab_name" {
  description = "Prefix applied to every resource in the lab (e.g. ztna-lab)"
  type        = string
}

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ca-central-1"
}

variable "tailnet" {
  description = "Tailscale tailnet name (e.g. example.com or the email used to create the account)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR for the public subnet housing the Tailscale subnet router"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR for the air-gapped private subnet (no internet route)"
  type        = string
  default     = "10.0.2.0/24"
}

variable "key_pair_name" {
  description = "Name of an existing EC2 key pair to attach to both instances. Leave null to rely on SSM/labuser keys only. The key pair must already exist in the target region."
  type        = string
  default     = null
}
