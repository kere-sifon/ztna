output "vpc_id" {
  description = "ID of the ZTNA lab VPC"
  value       = aws_vpc.this.id
}

output "public_subnet_id" {
  description = "ID of the public subnet (subnet router)"
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "ID of the air-gapped private subnet"
  value       = aws_subnet.private.id
}

output "subnet_router_sg_id" {
  description = "Security group ID for the Tailscale subnet router"
  value       = aws_security_group.subnet_router.id
}

output "jump_host_sg_id" {
  description = "Security group ID for the air-gapped jump host"
  value       = aws_security_group.jump_host.id
}

output "ssm_vpc_endpoint_ids" {
  description = "IDs of the SSM interface VPC endpoints (ssm, ssmmessages, ec2messages)"
  value       = { for k, v in aws_vpc_endpoint.ssm : k => v.id }
}
