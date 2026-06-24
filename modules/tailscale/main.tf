# ── Key Rotation Trigger ──────────────────────────────────────────────────────
# Rotation handle for the pre-auth key. Changing key_rotation_nonce (or running
# `terraform apply -replace` on this resource) forces the tailnet key to be
# regenerated. Because the subnet router instance tracks the key value via
# replace_triggered_by, regenerating the key also replaces the instance, so the
# new instance always boots with a fresh, unconsumed key.
resource "terraform_data" "key_rotation" {
  input = var.key_rotation_nonce
}

# ── Pre-Authorization Key ─────────────────────────────────────────────────────
# Issued to the subnet router EC2 instance so it can self-register without
# requiring interactive approval in the admin console.
# - non-ephemeral: the node persists after disconnection (subnet routers must
#   be long-lived devices)
# - expiry 3600s (1 hr): limits blast radius if the key leaks during bootstrap
# - tag:subnet-router: binds the device to the tag-based ACL policy below
resource "tailscale_tailnet_key" "subnet_router" {
  reusable      = false
  ephemeral     = false
  preauthorized = true
  expiry        = 3600

  tags = ["tag:subnet-router"]

  description = "${var.lab_name} subnet router bootstrap key rev ${terraform_data.key_rotation.output}"

  # Regenerate the key whenever the rotation nonce changes.
  lifecycle {
    replace_triggered_by = [terraform_data.key_rotation]
  }
}

# ── ACL Policy ────────────────────────────────────────────────────────────────
# Manages the entire tailnet ACL as code.
# WARNING: This resource OVERWRITES the tailnet ACL on every apply.
#          Use a dedicated lab tailnet to avoid disrupting other devices.
#
# Access model:
#   tag:admin      → the operator / red-team client that accesses the RDL
#   tag:subnet-router → the EC2 instance that advertises 10.0.2.0/24
#   tag:jump-host  → conceptual label for the air-gapped jump host
#                    (device does NOT run Tailscale; access is via the
#                     advertised subnet route 10.0.2.0/24)
#
# Policy: tag:admin may SSH (port 22) into the advertised private subnet.
#         All other traffic is denied by the implicit default-deny.
resource "tailscale_acl" "lab" {
  # The lab tailnet already has a non-default policy; allow Terraform to take
  # ownership of it. Only safe on a DEDICATED lab tailnet, as this overwrites
  # the entire ACL on every apply.
  overwrite_existing_content = true

  acl = jsonencode({
    tagOwners = {
      "tag:admin"         = []
      "tag:subnet-router" = []
      "tag:jump-host"     = []
    }

    acls = [
      {
        # tag:admin → jump host private subnet port 22 only.
        # tag:jump-host maps to the advertised route; the jump host
        # itself does not run a Tailscale daemon.
        action = "accept"
        src    = ["tag:admin"]
        dst    = ["${var.private_subnet_cidr}:22"]
      }
    ]

    # Auto-approve the advertised route from any device carrying
    # tag:subnet-router so the EC2 instance can self-register its route
    # without a second manual step.
    # NOTE: The Tailscale admin console still shows the route; this simply
    # removes the need to click Approve after every re-apply.
    autoApprovers = {
      routes = {
        "${var.private_subnet_cidr}" = ["tag:subnet-router"]
      }
    }
  })
}
