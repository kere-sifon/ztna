output "subnet_router_public_ip" {
  description = "Public IP of the Tailscale subnet router (for Tailscale admin console reference)"
  value       = module.ec2.subnet_router_public_ip
}

output "jump_host_private_ip" {
  description = "Private IP of the air-gapped RDL jump host"
  value       = module.ec2.jump_host_private_ip
}

output "jump_host_tailscale_hostname" {
  description = "Private DNS hostname of the jump host (reachable via Tailscale subnet route)"
  value       = module.ec2.jump_host_tailscale_hostname
}

output "vpc_id" {
  description = "ID of the ZTNA lab VPC"
  value       = module.vpc.vpc_id
}

output "jump_host_instance_id" {
  description = "EC2 instance ID of the jump host (used to open SSM sessions for pre-destroy chattr removal)"
  value       = module.ec2.jump_host_instance_id
}

output "subnet_router_instance_id" {
  description = "EC2 instance ID of the subnet router (SSM debugging access)"
  value       = module.ec2.subnet_router_instance_id
}

output "ssm_vpc_endpoint_ids" {
  description = "IDs of the SSM interface VPC endpoints enabling keyless jump host access"
  value       = module.vpc.ssm_vpc_endpoint_ids
}
