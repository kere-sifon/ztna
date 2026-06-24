#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

echo "=== Tailscale Subnet Router Bootstrap ==="

# ── IP Forwarding ─────────────────────────────────────────────────────────────
# Required for Tailscale subnet routing — the instance must forward packets
# between the tailscale0 interface and the VPC private subnet.
cat >> /etc/sysctl.d/99-tailscale.conf << 'SYSCTL'
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
SYSCTL
sysctl -p /etc/sysctl.d/99-tailscale.conf

# ── Install Tailscale ─────────────────────────────────────────────────────────
curl -fsSL https://pkgs.tailscale.com/stable/amazon-linux/2/tailscale.repo \
  -o /etc/yum.repos.d/tailscale.repo
yum install -y tailscale

systemctl enable --now tailscaled

# Brief wait for tailscaled socket
sleep 3

# ── Join Tailnet ──────────────────────────────────────────────────────────────
# --advertise-routes: announce the private air-gapped subnet to the tailnet.
#   Peers tagged tag:admin can reach hosts in this subnet after an operator
#   approves the advertised route in the Tailscale admin console.
# --advertise-tags: binds this device to tag:subnet-router; the ACL policy
#   allows tag:admin → private subnet:22 only.
# --accept-dns=false: prevents Tailscale from overriding the instance resolver.
tailscale up \
  --authkey="${tailscale_auth_key}" \
  --advertise-routes="${private_subnet_cidr}" \
  --advertise-tags=tag:subnet-router \
  --accept-dns=false

echo "=== Subnet router bootstrap complete ==="
