# AWS provider — region driven by variable
provider "aws" {
  region = var.aws_region
}

# Tailscale provider — OAuth credentials read from environment variables:
#   TAILSCALE_OAUTH_CLIENT_ID
#   TAILSCALE_OAUTH_CLIENT_SECRET
# Do NOT set oauth_client_id / oauth_client_secret in this file.
provider "tailscale" {
  tailnet = var.tailnet
}
