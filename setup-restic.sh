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
  RESTIC_PASSWORD_FILE \
  RESTIC_REMOTE_REPOSITORY

install_restic() {
  log "Installing restic package"
  apt install -y restic
  success "Restic installed"
}

create_password_file() {
  log "Creating restic password file"

  local pass_dir
  pass_dir=$(dirname -- "$RESTIC_PASSWORD_FILE")
  mkdir -p "$pass_dir"
  echo "$RESTIC_PASSWORD" > "$RESTIC_PASSWORD_FILE"

  chown -R "$USERNAME:$USERNAME" "$pass_dir"
  chmod 700 "$pass_dir"
  chmod 600 "$RESTIC_PASSWORD_FILE"

  success "Password file created at $RESTIC_PASSWORD_FILE"
}

setup_local_repository() {
  log "Setting up restic respository"

  mkdir "$RESTIC_REPOSITORY"
  chown "$USERNAME:$USERNAME" "$RESTIC_REPOSITORY"

  sudo -u "$USERNAME" RESTIC_PASSWORD_FILE="$RESTIC_PASSWORD_FILE" restic init --repo "$RESTIC_REPOSITORY"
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
    sudo -u "$USERNAME" RESTIC_PASSWORD_FILE="$RESTIC_PASSWORD_FILE" restic -r $RESTIC_REMOTE_REPOSITORY init
}

install_restic_wrappers() {
  log "Installing restic wrapper functions"

  local shell_dir="/home/$USERNAME/.config/bash"
  local wrapper_file="$shell_dir/restic.sh"

  mkdir -p "$shell_dir"

  cat > "$wrapper_file" <<EOF
restic-local() {
  RESTIC_REPOSITORY="$RESTIC_REPOSITORY" \\
  RESTIC_PASSWORD_FILE="\$RESTIC_PASSWORD_FILE" \\
  restic "\$@"
}

restic-remote() {
  RESTIC_REPOSITORY="$RESTIC_REMOTE_REPOSITORY" \\
  RESTIC_PASSWORD_FILE="\$RESTIC_PASSWORD_FILE" \\
  restic "\$@"
}
EOF

  chown -R "$USERNAME:$USERNAME" "$shell_dir"

  success "Wrappers installed at $wrapper_file"
}

ensure_shell_sources() {
  log "Ensuring shell config loads restic wrappers"

  local bashrc="/home/$USERNAME/.bashrc"
  local source_line='[ -f ~/.config/bash/restic.sh ] && source ~/.config/bash/restic.sh'

  if ! grep -Fxq "$source_line" "$bashrc"; then
    echo "" >> "$bashrc"
    echo "# Load restic wrappers" >> "$bashrc"
    echo "$source_line" >> "$bashrc"
  fi

  chown "$USERNAME:$USERNAME" "$bashrc"

  success "Shell updated"
}

main() { 
  install_restic
  create_password_file
  setup_local_repository
  generate_ssh_key
  setup_remote_repository
  install_restic_wrappers
  ensure_shell_sources
}

main