#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"
load_env

require_vars \
  MAIN_BASE_DIR \
  USERNAME \
  BACKUP_IP \
  SSH_PORT \
  BACKUP_SSH_ALIAS

install_restic() {
  log "Install restic package"
  apt install -y restic
  success "Restic installed"
}

setup_local_repository() {
  log "Setting up restic respository"

  mkdir "$MAIN_BASE_DIR/restic"
  chown "$USERNAME:$USERNAME" "$MAIN_BASE_DIR/restic"

  restic init --repo "$MAIN_BASE_DIR/restic"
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

add_ssh_config() {
  local config_path="/home/$USERNAME/.ssh/config"

  touch "$config_path"

  cat >> "$config_path" <<EOF
Host $BACKUP_SSH_ALIAS
  HostName $BACKUP_IP
  User $USERNAME
  Port $SSH_PORT
EOF

  chmod 600 "$config_path"
  chown "$USERNAME:$USERNAME" "$config_path"
}

setup_remote_repository() {
    sudo -u "$USERNAME" RESTIC_PASSWORD="$RESTIC_PASSWORD" restic -r sftp:$BACKUP_SSH_ALIAS:/srv/restic init
}

main() { 
  install_restic
  setup_local_repository
  generate_ssh_key
  add_ssh_config
  setup_remote_repository
}

main