variable "lab_name" {
  description = "Prefix applied to every resource in the lab"
  type        = string
}

variable "private_subnet_cidr" {
  description = "CIDR of the air-gapped subnet advertised through the subnet router"
  type        = string
}

variable "key_rotation_nonce" {
  description = "Bump this value to force regeneration of the subnet router pre-auth key (and, via replace_triggered_by, the subnet router instance)."
  type        = string
  default     = "1"
}
