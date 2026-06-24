# ── Lab identity ──────────────────────────────────────────────────────────────
lab_name = "ztna-lab"

# ── AWS ───────────────────────────────────────────────────────────────────────
aws_region = "ca-central-1"

# ── Tailscale ─────────────────────────────────────────────────────────────────
# Set to your tailnet name (shown in https://login.tailscale.com/admin/settings/general)
# Examples: "example.com", "user@gmail.com"
tailnet = "keresifon.isidore@gmail.com"

# ── Networking ────────────────────────────────────────────────────────────────
vpc_cidr            = "10.0.0.0/16"
public_subnet_cidr  = "10.0.1.0/24"
private_subnet_cidr = "10.0.2.0/24"
key_pair_name = "ztna-lab-key"