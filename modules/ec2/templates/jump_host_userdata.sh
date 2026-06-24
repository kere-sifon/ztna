#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

echo "=== Air-Gapped RDL Jump Host Bootstrap ==="

# ══════════════════════════════════════════════════════════════
# 1. CIS BASELINE
# ══════════════════════════════════════════════════════════════

# Disable unnecessary services that have no role on an air-gapped host
systemctl disable bluetooth  2>/dev/null || true
systemctl stop    bluetooth  2>/dev/null || true
systemctl disable avahi-daemon 2>/dev/null || true
systemctl stop    avahi-daemon 2>/dev/null || true

# Set restrictive default umask for all interactive and login shells
if grep -q '^umask' /etc/profile; then
  sed -i 's/^umask [0-9]*/umask 027/' /etc/profile
else
  echo 'umask 027' >> /etc/profile
fi

# ══════════════════════════════════════════════════════════════
# 2. LOCAL UNIX USERS & RBAC (non-AD)
# ══════════════════════════════════════════════════════════════

groupadd -f rdl-users
groupadd -f rdl-readonly

# Create labuser if it does not already exist
id labuser 2>/dev/null || useradd -m -g rdl-users -s /bin/bash labuser
usermod -aG rdl-users labuser

# Restrict home directory — 750 prevents other-read of home contents
chmod 750 /home/labuser

# Provision .ssh directory; actual authorized_keys populated out-of-band
# (SSM Parameter Store / secrets manager pipeline)
mkdir  -p /home/labuser/.ssh
chmod 700 /home/labuser/.ssh
touch     /home/labuser/.ssh/authorized_keys
chmod 600 /home/labuser/.ssh/authorized_keys
chown -R  labuser:rdl-users /home/labuser/.ssh

# ══════════════════════════════════════════════════════════════
# 3. EXPORT CONTROL BANNER (/etc/issue.net)
# ══════════════════════════════════════════════════════════════

cat > /etc/issue.net << 'BANNER'
+------------------------------------------------------------------+
|          RESTRICTED SYSTEM -- AUTHORIZED ACCESS ONLY            |
|                                                                  |
|  This system is part of an Export Controlled Research &          |
|  Development Lab (RDL). Access is restricted to authorized       |
|  personnel. Unauthorized use is prohibited and may be subject    |
|  to criminal prosecution under ITAR/EAR and the CFAA.           |
|                                                                  |
|  ALL ACTIVITY IS MONITORED AND LOGGED.                          |
+------------------------------------------------------------------+
BANNER

# ══════════════════════════════════════════════════════════════
# 4. EXPORT CONTROL INTERACTIVE GATE (ForceCommand)
# ══════════════════════════════════════════════════════════════
# Executed as ForceCommand for every SSH session.
# Requires the user to type ACCEPT before a shell is granted.
# Acceptance and rejection events are logged via logger(1) with
# the program tag EXPORT_CONTROL so rsyslog can route them.

cat > /etc/ssh/export_control_gate.sh << 'GATE'
#!/bin/bash
# Export Control Interactive Gate — sourced as sshd ForceCommand

cat << 'WARNING'

+------------------------------------------------------------------+
|  EXPORT CONTROL WARNING — READ CAREFULLY BEFORE PROCEEDING      |
+------------------------------------------------------------------+
|                                                                  |
|  This host holds technology controlled under ITAR / EAR.        |
|  Access is limited to cleared, authorized personnel only.       |
|                                                                  |
|  * Your session is being logged (user, source IP, timestamp)    |
|  * Unauthorized access or data exfiltration is a federal crime  |
|  * Violations may result in civil and criminal penalties         |
|                                                                  |
+------------------------------------------------------------------+

WARNING

read -r -p "Type ACCEPT to acknowledge and continue, or press Ctrl+C to exit: " RESPONSE

if [ "${RESPONSE}" = "ACCEPT" ]; then
    logger -t EXPORT_CONTROL \
      "ACCEPTED user=${USER:-unknown} src=${SSH_CONNECTION%% *} ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    exec "${SHELL:-/bin/bash}"
else
    logger -t EXPORT_CONTROL \
      "REJECTED user=${USER:-unknown} src=${SSH_CONNECTION%% *} ts=$(date -u +%Y-%m-%dT%H:%M:%SZ) response=${RESPONSE:-<empty>}"
    echo "Access denied. Session terminated." >&2
    exit 1
fi
GATE

chmod 755 /etc/ssh/export_control_gate.sh
chown root:root /etc/ssh/export_control_gate.sh

# ══════════════════════════════════════════════════════════════
# 5. SSH HARDENING (sshd_config)
# ══════════════════════════════════════════════════════════════
# ForceCommand must come AFTER the gate script is in place.

cat > /etc/ssh/sshd_config << 'SSHD'
# sshd_config — RDL Jump Host
# CIS-hardened / Export Control compliant

Port 22
AddressFamily inet
ListenAddress 0.0.0.0

# ── Authentication ────────────────────────────────────────────
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
MaxAuthTries 3
LoginGraceTime 30

# ── Session ───────────────────────────────────────────────────
ClientAliveInterval 300
ClientAliveCountMax 0

# ── Security hardening ────────────────────────────────────────
X11Forwarding no
AllowTcpForwarding no

# ── Logging & banner ──────────────────────────────────────────
PrintLastLog yes
Banner /etc/issue.net
SyslogFacility AUTHPRIV
LogLevel VERBOSE

# ── Restrict to rdl-users group only ─────────────────────────
AllowGroups rdl-users

# ── Export control gate applied to every session ─────────────
ForceCommand /etc/ssh/export_control_gate.sh
SSHD

# ══════════════════════════════════════════════════════════════
# 6. RSYSLOG AUDIT LOGGING
# ══════════════════════════════════════════════════════════════

cat > /etc/rsyslog.d/10-export-control-audit.conf << 'RSYSLOG'
# Export Control Audit Logging
# Routes EXPORT_CONTROL gate events and auth events to separate,
# append-only log files. Both files are hardened with chattr +a below.

# Export control gate events tagged by export_control_gate.sh
if $programname == 'EXPORT_CONTROL' then /var/log/export_control_audit.log
& stop

# SSH authentication and privilege escalation events
auth,authpriv.*  /var/log/auth_audit.log

# ──────────────────────────────────────────────────────────────
# FUTURE: Remote syslog forwarding over TLS to aggregator (port 6514)
# Uncomment and replace <AGGREGATOR_FQDN> when a central syslog
# aggregator is provisioned (e.g. Graylog, Loki, or a SIEM).
#
# module(load="omfwd")
# action(
#   type                    = "omfwd"
#   target                  = "<AGGREGATOR_FQDN>"
#   port                    = "6514"
#   protocol                = "tcp"
#   StreamDriver            = "gtls"
#   StreamDriverMode        = "1"
#   StreamDriverAuthMode    = "x509/name"
#   StreamDriverPermittedPeers = "<AGGREGATOR_FQDN>"
#   queue.type              = "LinkedList"
#   queue.filename          = "fwd_rsyslog"
#   queue.saveOnShutdown    = "on"
#   action.resumeRetryCount = "-1"
# )
# ──────────────────────────────────────────────────────────────
RSYSLOG

# Create log files before rsyslog starts writing to them
touch /var/log/export_control_audit.log
touch /var/log/auth_audit.log
chmod 640 /var/log/export_control_audit.log
chmod 640 /var/log/auth_audit.log
chown root:adm /var/log/export_control_audit.log
chown root:adm /var/log/auth_audit.log

systemctl restart rsyslog

# Apply append-only flag (tamper-evident).
# IMPORTANT — TEARDOWN: Before running terraform destroy, you MUST remove
# this flag from the instance via SSM Session Manager:
#   aws ssm start-session --target <instance-id>
#   sudo chattr -a /var/log/export_control_audit.log /var/log/auth_audit.log
# Failure to do so will prevent user-data cleanup on termination.
chattr +a /var/log/export_control_audit.log
chattr +a /var/log/auth_audit.log

# ══════════════════════════════════════════════════════════════
# 7. RELOAD SSHD
# ══════════════════════════════════════════════════════════════
systemctl restart sshd

echo "=== Jump host bootstrap complete ==="
