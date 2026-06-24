output "provisioning_key" {
  description = "Pre-authorization key passed to the subnet router EC2 user_data. Treat as a secret."
  value       = tailscale_tailnet_key.subnet_router.key
  sensitive   = true
}
