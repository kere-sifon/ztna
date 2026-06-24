variable "lab_name" {
  description = "Prefix applied to every resource in the lab"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR for the public subnet (subnet router)"
  type        = string
}

variable "private_subnet_cidr" {
  description = "CIDR for the air-gapped private subnet"
  type        = string
}

variable "aws_region" {
  description = "AWS region (used for AZ selection)"
  type        = string
}
