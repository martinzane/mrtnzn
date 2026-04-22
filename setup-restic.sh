#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  USERNAME \
  BACKUP_IP \
  SSH_PORT \
  RESTIC_REPOSITORY \
  RESTIC_PASSWORD \
  RESTIC_REMOTE_REPOSITORY

install_restic() {
  log "Install restic package"
  apt install -y restic
  success "Restic installed"
}

setup_local_repository() {
  log "Setting up restic respository"

  mkdir "$RESTIC_REPOSITORY"
  chown "$USERNAME:$USERNAME" "$RESTIC_REPOSITORY"

  sudo -u "$USERNAME" RESTIC_PASSWORD="$RESTIC_PASSWORD" restic init --repo "$RESTIC_REPOSITORY"
}

generate_ssh_key() {
  local key_path="/home/$USERNAME/.ssh/id_ed25519"

  # Generate key if it doesn't exist
  if [ ! -f "$key_path" ]; then
    sudo -u "$USERNAME" ssh-keygen -t ed25519 -f "$key_path" -N ""
    echo "SSH key generated for $USERNAME"
  else
    echo "SSH key already exists for $USERNAME"
  fi

  # Read public key
  local pub_key
  pub_key=$(cat "$key_path.pub")

  echo ""
  echo "Run this on the TARGET server as $USERNAME:"
  echo ""
  echo "mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '$pub_key' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"

  read -rp "Press Enter to continue..."
}

setup_remote_repository() {
    sudo -u "$USERNAME" RESTIC_PASSWORD="$RESTIC_PASSWORD" restic -r $RESTIC_REMOTE_REPOSITORY init
}

main() { 
  install_restic
  setup_local_repository
  generate_ssh_key
  setup_remote_repository
}

main