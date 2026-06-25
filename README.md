# ZTNA Lab — Air-Gapped Research & Development Lab (RDL)

Hands-on Terraform lab simulating a Zscaler ZPA connector pattern using
Tailscale on AWS. The architecture mirrors secure hardware design centers
(e.g. Celestica HPS) where an export-controlled VLAN must remain air-gapped
while allowing authenticated, policy-enforced remote access.

---

## Concept Map — This Lab vs. Zscaler ZPA

| This Lab (Tailscale) | Zscaler ZPA Equivalent | JD Requirement |
|---|---|---|
| **Subnet Router** (`tag:subnet-router` EC2, public subnet) | ZPA App Connector | Deploy and manage App Connectors in customer environments |
| **ACL Policy** (HuJSON, managed via Terraform) | ZPA Access Policy | Define and enforce least-privilege access policies |
| **Advertised Route** (`--advertise-routes=10.0.2.0/24`) | ZPA Application Segment (CIDR) | Configure Application Segments for protected resources |
| **Tag-based access** (`tag:admin → 10.0.2.0/24:22`) | ZPA User/Group policy | Implement identity-based, attribute-driven access control |
| **Coordination Server** (`controlplane.tailscale.com`) | Zscaler Cloud (`*.zscloud.net`) | Understand cloud-brokered zero-trust connectivity |
| **OAuth App** (Client Credentials via env vars) | ZPA Service Account / SCIM API | Automate ZPA provisioning via API/Terraform |
| **Private Subnet** (`10.0.2.0/24`, no IGW route) | ZPA Protected Resource Segment | Isolate export-controlled / ITAR assets from internet |
| **Append-only logs** (`chattr +a`) | Tamper-evident SIEM audit trail | Meet audit and compliance logging requirements |
| **ForceCommand banner** (`export_control_gate.sh`) | ZPA Browser Isolation + Legal Banner | ITAR/EAR acceptable-use acknowledgement on access |
| **Local RBAC** (`rdl-users` / `rdl-readonly` groups) | ZPA SCIM Group provisioning | Manage access groups without full AD/IdP integration |

---

## Architecture

```
Internet
    │
    ▼
[IGW] ──── Public Subnet 10.0.1.0/24
                │
        [Subnet Router EC2]
         tag:subnet-router
         source_dest_check=false
         Tailscale ↔ controlplane.tailscale.com
                │ advertises 10.0.2.0/24
                │
    ┌───────────▼──────────────────┐
    │  Private Subnet 10.0.2.0/24  │
    │  (no IGW/NAT route — airgap) │
    │                              │
    │  [Jump Host EC2]             │
    │   SSH hardened               │
    │   Export Control Gate        │
    │   Append-only audit logs     │
    │   SSM agent (keyless mgmt)   │
    └──────────────────────────────┘
            │ 443/TCP (in-VPC only)
            ▼
[VPC Interface Endpoints] ssm / ssmmessages / ec2messages
    (or pre-existing account-level endpoints)

Tailscale Client (tag:admin)
    └── WireGuard tunnel → Subnet Router → Jump Host :22
```

> **Air-gap note:** The private subnet has **no default route** — no IGW and no
> NAT gateway — so nothing in it can reach the public internet. There is also no
> inbound path from the internet. Keyless management still works because the
> jump host runs the SSM agent and reaches AWS over `443/TCP` via three **VPC
> interface endpoints** (`ssm`, `ssmmessages`, `ec2messages`) that this lab
> creates in the private subnet. Their security group accepts `443/TCP` inbound
> from the jump host SG only, so this traffic never leaves the VPC and the
> air-gap is preserved.

> **SSM access:** The jump host reaches AWS SSM endpoints via three VPC
> Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`) in the private
> subnet. Their security group accepts `443/TCP` from the jump host SG only.
> No NAT gateway is needed and no traffic leaves the VPC.

---

## Prerequisites

| Tool | Minimum version |
|---|---|
| Terraform | >= 1.10 |
| AWS CLI | v2 |
| Tailscale account | Dedicated lab tailnet (free tier is fine) |
| S3 bucket | Pre-created, with versioning enabled |

### S3 State Bucket

```bash
aws s3api create-bucket \
  --bucket your-tfstate-bucket \
  --region ca-central-1 \
  --create-bucket-configuration LocationConstraint=ca-central-1

aws s3api put-bucket-versioning \
  --bucket your-tfstate-bucket \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-encryption \
  --bucket your-tfstate-bucket \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
```

---

## Setup

### 1. Create a Tailscale OAuth Client

1. Open [Tailscale Admin Console → Settings → OAuth Clients](https://login.tailscale.com/admin/settings/oauth)
2. Click **Generate OAuth Client**
3. Grant scopes: **Auth Keys** (write) and **Policy File** (write)
4. Add pre-approved tags: `tag:subnet-router`, `tag:admin`, `tag:jump-host`
5. Save the **Client ID** and **Client Secret**

### 2. Export OAuth Credentials

```bash
export TAILSCALE_OAUTH_CLIENT_ID="tskey-client-xxxxxxxxxxxxxxxx"
export TAILSCALE_OAUTH_CLIENT_SECRET="tskey-client-secret-xxxxxxxxxxxxxxxx"
```

These are read by the Tailscale provider at plan/apply time. They are never
written to `.tfvars`, state, or any file.

### 3. Configure tfvars

Edit `terraform.tfvars`:

```hcl
lab_name = "ztna-lab"
aws_region = "ca-central-1"
tailnet  = "your-tailnet-name"   # shown in Tailscale Admin → Settings
```

Update `backend.tf` to replace `your-tfstate-bucket` with your actual bucket name.

### 4. Initialize Terraform

```bash
terraform init
```

### 5. Plan and Apply

```bash
terraform plan -out=tfplan
terraform apply tfplan
```

Terraform will output:
- `subnet_router_public_ip` — visible in the Tailscale admin console after registration
- `jump_host_private_ip` — the target for SSH via Tailscale
- `jump_host_tailscale_hostname` — AWS private DNS name
- `vpc_id`

### 6. Approve the Advertised Subnet Route

After apply, the subnet router will register itself and advertise `10.0.2.0/24`.
**This route requires manual approval** in the Tailscale admin console:

1. Go to [Tailscale Admin → Machines](https://login.tailscale.com/admin/machines)
2. Find the `ztna-lab-subnet-router` machine
3. Click **Edit route settings** → enable `10.0.2.0/24`

### 7. Add Your Device as tag:admin

Your Tailscale client device must carry the `tag:admin` tag for the ACL
to permit access. In the admin console, edit the device and add `tag:admin`,
or include it in your Tailscale client's auth key tags.

### 8. Test SSH Access

From a machine with Tailscale installed and `tag:admin`:

```bash
# Confirm the subnet route is active
tailscale status

# SSH to the jump host via its private IP (routed through the subnet router)
ssh labuser@<jump_host_private_ip>
```

You will see:
1. The `/etc/issue.net` restricted-access banner
2. The interactive export control gate prompt
3. Type `ACCEPT` to proceed — this is logged to `/var/log/export_control_audit.log`

---

## Teardown

> **Important:** The append-only (`chattr +a`) flag on the audit log files
> prevents `terraform destroy` from completing cleanly because the OS cannot
> remove append-only files during EC2 termination cleanup. Remove the flag
> first via SSM Session Manager.

### Step 1 — Remove chattr +a via SSM

```bash
# Open an SSM session to the jump host
aws ssm start-session \
  --target "$(terraform output -raw jump_host_instance_id)" \
  --region ca-central-1

# Inside the session:
sudo chattr -a /var/log/export_control_audit.log
sudo chattr -a /var/log/auth_audit.log
exit
```

The jump host has the AmazonSSMManagedInstanceCore role attached and reaches SSM via three VPC Interface Endpoints (ssm, ssmmessages, ec2messages) created in the private subnet — no NAT gateway is required and the air-gap is fully preserved.

### Step 2 — Destroy Infrastructure

```bash
terraform destroy
```

### Step 3 — Clean up S3 State

```bash
aws s3 rm s3://your-tfstate-bucket/ztna-lab/terraform.tfstate
aws s3 rm s3://your-tfstate-bucket/ztna-lab/terraform.tfstate.tflock
```

---

## Rotating the Subnet Router Key

The subnet router's pre-auth key is **non-reusable** — once the first instance
consumes it, it cannot be reused. If you replace the subnet router instance you
must also regenerate the key, or the new instance will fail to register.

Two ways to rotate:

**Option A — bump the rotation nonce (recommended):** change
`key_rotation_nonce` in the `tailscale` module (e.g. `"1"` → `"2"`). This
regenerates the key, and because the instance tracks the key value via
`replace_triggered_by`, the subnet router is automatically replaced with the
fresh key.

**Option B — force-replace everything explicitly:**

```bash
terraform apply \
  -replace="module.tailscale.tailscale_tailnet_key.subnet_router" \
  -replace="module.ec2.aws_instance.subnet_router" \
  -replace="module.ec2.aws_instance.jump_host"
```

> The dependency runs key → instance (the instance's user_data consumes the key
> value), so the reverse can't be auto-wired without a cycle. Always rotate by
> replacing the **key**; the subnet router instance follows automatically.

---

## Security Notes

| Control | Detail |
|---|---|
| **No secrets in files** | Tailscale OAuth credentials only via env vars; auth key is `sensitive = true` in state |
| **Air-gap enforcement** | Private subnet has no default route (no IGW, no NAT) and no inbound from internet; SSM reaches AWS over 443/TCP via VPC Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`), not a NAT gateway, so traffic never leaves the VPC |
| **Keyless jump host mgmt** | Jump host carries `AmazonSSMManagedInstanceCore`; manage via SSM Session Manager without SSH keys |
| **Tamper-evident logs** | `chattr +a` makes audit logs append-only; root cannot delete entries |
| **IMDSv2 required** | Both instances enforce `http_tokens = "required"` blocking SSRF-based metadata theft |
| **Encrypted EBS** | Root volumes on both instances are gp3 encrypted |
| **ForceCommand gate** | Every SSH session passes through the export control acknowledgement script |
| **No password auth** | `PasswordAuthentication no` enforced in sshd_config |
| **Group-scoped SSH** | `AllowGroups rdl-users` — only provisioned lab users can authenticate |
