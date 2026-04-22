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
  BACKUP_IP \
  MAIN_IP \
  RESTIC_REPOSITORY

configure_firewall() {
  log "Configuring firewall"

  ufw default deny incoming
  ufw default allow outgoing

  ufw allow from "$MAIN_IP" to any port "$SSH_PORT" proto tcp

  ufw --force enable

  success "Firewall locked down"
}

setup_restic_directory() {
  log "Setting up restic directory"

  mkdir -p "$RESTIC_REPOSITORY"
  chown "$USERNAME:$USERNAME" "$RESTIC_REPOSITORY"
  chmod 700 "$RESTIC_REPOSITORY"

  success "Restic directory ready"
}

final_message() {
  log "Setup complete"

  echo ""
  echo "Backup server ready"
  echo ""
  echo "Next steps:"
  echo "1. Test SSH:"
  echo "   ssh -p $SSH_PORT $USERNAME@$BACKUP_IP"
  echo ""
  echo "2. Verify access from main VPS"
  echo ""
  echo "3. Configure backups to:"
  echo "   /backups"
  echo ""

  success "Backup VPS ready"
}

main() {
  log "Starting Backup VPS setup"
  update_system
  install_packages
  setup_swap
  create_user
  setup_ssh_keys
  harden_ssh
  harden_kernel_network
  configure_firewall
  configure_fail2ban
  enable_auto_updates
  set_timezone
  setup_restic_directory
  final_message
}

main