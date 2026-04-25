#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars USERNAME

SERVICE_NAME="gitea-backup"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
TIMER_FILE="/etc/systemd/system/${SERVICE_NAME}.timer"

SCRIPT_PATH="/home/${USERNAME}/scripts/backup-gitea.sh"

create_service() {
  log "Creating systemd service"

  cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Gitea Restic Backup
After=docker.service

[Service]
Type=oneshot
User=root
ExecStart=$SCRIPT_PATH
EOF

  success "Service created"
}

create_timer() {
  log "Creating systemd timer"

  cat > "$TIMER_FILE" <<EOF
[Unit]
Description=Run Gitea backup daily at 02:00

[Timer]
OnCalendar=*-*-* 02:00:00
Persistent=true
AccuracySec=1min

[Install]
WantedBy=timers.target
EOF

  success "Timer created"
}

enable_timer() {
  log "Reloading systemd"

  systemctl daemon-reexec
  systemctl daemon-reload

  log "Enabling and starting timer"
  systemctl enable --now ${SERVICE_NAME}.timer

  success "Timer enabled"
}

main() {
  log "Setting up Gitea backup systemd units"

  create_service
  create_timer
  enable_timer

  log "Active timers:"
  systemctl list-timers | grep ${SERVICE_NAME} || true

  success "Setup complete"
}

main