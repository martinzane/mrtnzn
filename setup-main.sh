#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  PUBKEY \
  USERNAME \
  SSH_PORT \
  TIMEZONE \
  DOMAIN 

install_docker() {
  log "Installing Docker"

  if command -v docker &>/dev/null; then
    error "Docker exists, skipping"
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

  log "Verifying Docker"
  if docker run --rm hello-world &>/dev/null; then
    success "Docker ready"
  else
    error "Docker verification failed"
  fi
}

configure_docker_daemon() {
  log "Configuring Docker"

  mkdir -p /etc/docker

  cat > /etc/docker/daemon.json <<EOF
{
  "icc": false,
  "live-restore": true,
  "userland-proxy": false
}
EOF

  systemctl restart docker
  success "Docker configured"
}

configure_firewall() {
  log "Configuring firewall"

  ufw default deny incoming
  ufw default allow outgoing

  ufw allow "$SSH_PORT/tcp"
  ufw allow 80/tcp
  ufw allow 443/tcp

  ufw --force enable
  success "Firewall active"
}

final_message() {
  log "Setup complete"
  echo "1. SSH test:"
  echo "   ssh -p $SSH_PORT $USERNAME@$DOMAIN"
  echo "2. Verify access before closing this session"
  success "VPS ready"
}

main() {
  log "Starting VPS setup"
  update_system
  install_packages
  setup_swap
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