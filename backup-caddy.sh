#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"
load_env

require_vars \
  MAIN_BASE_DIR

# Maximum number of backups to keep
MAX_BACKUPS=4

backup_caddy() {
    log "Starting Caddy backup"

    TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
    BACKUP_DIR="/backups/caddy/$TIMESTAMP"

    # Create backup folder
    mkdir -p "$BACKUP_DIR"

    # Copy the caddy directory
    cp -r "$MAIN_BASE_DIR/caddy" "$BACKUP_DIR/"

    # Set permissions (ownership is already correct)
    chmod -R 700 "$BACKUP_DIR"

    success "Caddy backup completed: $BACKUP_DIR"

    # Remove old backups if exceeding MAX_BACKUPS
    local backups
    backups=(/backups/caddy/*)
    if [ "${#backups[@]}" -gt "$MAX_BACKUPS" ]; then
        # Sort directories by modification time and remove the oldest
        local old_backups
        old_backups=$(ls -1dt /backups/caddy/* | tail -n +$((MAX_BACKUPS+1)))
        for dir in $old_backups; do
            rm -rf "$dir"
            log "Removed old backup: $dir"
        done
    fi
}

main() {
    backup_caddy
}

main