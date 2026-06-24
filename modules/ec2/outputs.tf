output "subnet_router_public_ip" {
  description = "Public IP of the Tailscale subnet router"
  value       = aws_instance.subnet_router.public_ip
}

output "jump_host_private_ip" {
  description = "Private IP of the air-gapped RDL jump host"
  value       = aws_instance.jump_host.private_ip
}

output "jump_host_tailscale_hostname" {
  description = "Private DNS hostname of the jump host (reachable via Tailscale advertised route)"
  value       = aws_instance.jump_host.private_dns
}

output "subnet_router_instance_id" {
  description = "Instance ID of the subnet router (for SSM sessions)"
  value       = aws_instance.subnet_router.id
}

output "jump_host_instance_id" {
  description = "Instance ID of the jump host (for SSM sessions pre-chattr-removal)"
  value       = aws_instance.jump_host.id
}
