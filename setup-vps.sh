#!/bin/bash

set -Eeuo pipefail
trap 'echo "[!] Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  PUBKEY \
  USERNAME \
  SSH_PORT \
  TIMEZONE \
  DOMAIN 

update_system() {
  log "Updating system..."
  apt update
  DEBIAN_FRONTEND=noninteractive apt upgrade -y
}

setup_swap() {
    log "Setting up 1GB swap file..."

    if swapon --show | grep -q "/swapfile"; then
        echo "[!] Swap already exists, skipping..."
        return
    fi

    fallocate -l 1G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile

    echo '/swapfile none swap sw 0 0' >> /etc/fstab

    log "Swap setup complete."
}

install_packages() {
  log "Installing base packages..."
  apt install -y ufw unattended-upgrades fail2ban
}

install_docker() {
  log "Installing Docker..."

  if command -v docker &>/dev/null; then
    echo "[!] Docker already installed, skipping..."
    return
  fi

apt update -y
apt install ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Signed-By: /etc/apt/keyrings/docker.asc
EOF

  apt update -y
    
  apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

  log "Verifying Docker installation..."
  if docker run --rm hello-world &>/dev/null; then
    echo "[+] Docker installed and verified successfully."
  else
    echo "[!] Docker installation failed or 'hello-world' test failed."
  fi
}

configure_docker_daemon() {
  log "Configuring Docker daemon security..."

  mkdir -p /etc/docker

  cat > /etc/docker/daemon.json <<EOF
{
  "icc": false,
  "live-restore": true,
  "userland-proxy": false
}
EOF

  systemctl restart docker
}

create_user() {
  log "Creating user..."

  if id -u "$USERNAME" &>/dev/null; then
    echo "[!] User already exists, skipping..."
  else
    adduser "$USERNAME"
  fi

  usermod -aG sudo "$USERNAME"
}

setup_ssh_keys() {
  log "Setting up SSH keys..."

  local ssh_dir="/home/$USERNAME/.ssh"

  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"

  echo "$PUBKEY" > "$ssh_dir/authorized_keys"
  chmod 600 "$ssh_dir/authorized_keys"

  chown -R "$USERNAME:$USERNAME" "$ssh_dir"
}

harden_ssh() {
  log "Hardening SSH..."

  cat > /etc/ssh/sshd_config.d/99-hardening.conf <<EOF
# SSH Hardening

Port $SSH_PORT
PermitRootLogin no
PasswordAuthentication no
PermitEmptyPasswords no
ChallengeResponseAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AuthenticationMethods publickey

AllowUsers $USERNAME
MaxAuthTries 5 
LoginGraceTime 30

ClientAliveInterval 300
ClientAliveCountMax 2

AllowTcpForwarding yes
X11Forwarding no
AllowAgentForwarding no
PermitTunnel no

MaxSessions 2
MaxStartups 10:30:60

LogLevel VERBOSE
EOF

  log "Testing SSH config..."
  sshd -t

  log "Restarting SSH..."
  systemctl restart ssh
}

harden_kernel_network() {
    log "Applying kernel and network hardening..."

    cat > /etc/sysctl.d/99-hardening.conf <<EOF
# Kernel & Network Hardening
net.ipv4.ip_forward = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.tcp_syncookies = 1
EOF

    sysctl --system
}

configure_firewall() {
  log "Configuring firewall..."

  ufw default deny incoming
  ufw default allow outgoing

  ufw allow "$SSH_PORT/tcp"
  ufw allow 80/tcp
  ufw allow 443/tcp

  ufw --force enable
}

configure_fail2ban() {
  log "Configuring fail2ban..."

  cat > /etc/fail2ban/jail.local <<EOF
[DEFAULT]
bantime = 24h
findtime = 10m
maxretry = 5
backend = systemd

[sshd]
enabled = true
port = $SSH_PORT
logpath = %(sshd_log)s
EOF

  systemctl enable fail2ban
  systemctl start fail2ban

  log "fail2ban installed and active."
}

enable_auto_updates() {
    log "Enabling automatic security updates..."

    cat > /etc/apt/apt.conf.d/20-auto-upgrades <<EOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

    systemctl enable --now unattended-upgrades
}

set_timezone() {
  log "Setting timezone..."
  timedatectl set-timezone "$TIMEZONE"
}

final_message() {
  log "Done! IMPORTANT:"
  echo "1. Open a new SSH session:"
  echo "   ssh -p $SSH_PORT $USERNAME@$DOMAIN"
  echo "2. Verify login works BEFORE closing this session!"
}

# =========================
# Main
# =========================

main() {
  update_system
  setup_swap
  install_packages
  install_docker
  configure_docker_daemon
  create_user
  setup_ssh_keys
  harden_ssh
  harden_kernel_network
  configure_firewall
  configure_fail2ban
  enable_auto_updates
  set_timezone
  final_message
}

main