#!/bin/bash

log() {
  echo -e "\n[+] $1"
}

error() {
  echo -e "\n[!] $1" >&2
}

success() {
  echo -e "\n[✓] $1"
}

load_env() {
  if [ ! -f ".env" ]; then
    error ".env file not found!"
    exit 1
  fi

  set -a
  source .env
  set +a
}

require_vars() {
  local missing=0

  for var in "$@"; do
    if [ -z "${!var:-}" ]; then
      error "Missing required variable: $var"
      missing=1
    fi
  done

  if [ "$missing" -eq 1 ]; then
    error "Exiting due to missing variables."
    exit 1
  fi
}

update_system() {
  log "Updating system"

  apt update
  DEBIAN_FRONTEND=noninteractive apt upgrade -y

  success "System updated"
}

install_packages() {
  log "Installing base packages"
  apt install -y ufw unattended-upgrades fail2ban
  success "Packages installed"
}

setup_swap() {
  log "Configuring swap"

  if swapon --show | grep -q "/swapfile"; then
    error "Swap exists, skipping"
    return
  fi

  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile

  echo '/swapfile none swap sw 0 0' >> /etc/fstab

  success "Swap ready"
}

create_user() {
  log "Creating user"

  if id -u "$USERNAME" &>/dev/null; then
    error "User exists, skipping"
  else
    adduser "$USERNAME"
    success "User created"
  fi

  usermod -aG sudo "$USERNAME"
  success "User granted sudo"
}

setup_ssh_keys() {
  log "Setting SSH keys"

  local ssh_dir="/home/$USERNAME/.ssh"

  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"

  echo "$PUBKEY" > "$ssh_dir/authorized_keys"
  chmod 600 "$ssh_dir/authorized_keys"

  chown -R "$USERNAME:$USERNAME" "$ssh_dir"

  success "SSH keys set"
}

harden_ssh() {
  log "Hardening SSH"

  cat > /etc/ssh/sshd_config.d/99-hardening.conf <<EOF
# SSH Hardening
AcceptEnv TERM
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

  log "Testing SSH config"
  sshd -t

  log "Restarting SSH"
  systemctl restart ssh
  success "SSH secured"
}


harden_kernel_network() {
    log "Applying kernel hardening"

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
    success "Kernel hardened"
}

configure_fail2ban() {
  log "Setting up fail2ban"

  cat > /etc/fail2ban/jail.local <<EOF
[DEFAULT]
bantime = 24h
findtime = 10m
maxretry = 3
backend = systemd

[sshd]
enabled = true
port = $SSH_PORT
logpath = %(sshd_log)s
EOF

  systemctl enable fail2ban
  systemctl start fail2ban

  success "fail2ban active"
}

enable_auto_updates() {
  log "Enabling auto updates"

  cat > /etc/apt/apt.conf.d/20-auto-upgrades <<EOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

  systemctl enable --now unattended-upgrades

  success "Auto updates enabled"
}

set_timezone() {
  log "Setting timezone"

  timedatectl set-timezone "$TIMEZONE"

  success "Timezone set"
}

setup_backups_directory() {
  log "Setting up backup directory"

  mkdir -p /backups
  chown "$USERNAME:$USERNAME" /backups
  chmod 700 /backups

  success "Backups directory ready"
}
