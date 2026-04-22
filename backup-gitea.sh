#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  USERNAME \
  GITEA_DIR \
  RESTIC_REPOSITORY \
  RESTIC_REMOTE_REPOSITORY \
  RESTIC_PASSWORD_FILE

backup_gitea() {
  log "Starting gitea backup"

  DUMP_DIR="$GITEA_DIR/data"
  FILE="$DUMP_DIR/gitea-dump.zip"

  # Ensure old dump does not interfere
  rm -f "$FILE"

  log "Creating gitea dump (fixed filename)"

  # Create dump inside container at a stable path
  docker exec -u git gitea gitea dump \
    -c /data/gitea/conf/app.ini \
    --file /tmp/gitea-dump.zip

  # Copy dump out of container
  docker cp gitea:/tmp/gitea-dump.zip "$FILE"

  # Clean up inside container
  docker exec gitea rm -f /tmp/gitea-dump.zip

  if [ ! -f "$FILE" ]; then
    error "Dump file not found!"
    exit 1
  fi

  chown "$USERNAME:$USERNAME" "$FILE"

  log "Backing up to local and remote repositories"

  if sudo -u "$USERNAME" \
    RESTIC_REPOSITORY="$RESTIC_REPOSITORY" \
    RESTIC_PASSWORD_FILE="$RESTIC_PASSWORD_FILE" \
    restic backup "$FILE" && \
    
    sudo -u "$USERNAME" \
    RESTIC_REPOSITORY="$RESTIC_REMOTE_REPOSITORY" \
    RESTIC_PASSWORD_FILE="$RESTIC_PASSWORD_FILE" \
    restic backup "$FILE"; then

    log "Applying retention policy (keep last 3 snapshots)"

    # Local retention
    sudo -u "$USERNAME" \
      RESTIC_REPOSITORY="$RESTIC_REPOSITORY" \
      RESTIC_PASSWORD_FILE="$RESTIC_PASSWORD_FILE" \
      restic forget --keep-last 3 --prune

    # Remote retention
    sudo -u "$USERNAME" \
      RESTIC_REPOSITORY="$RESTIC_REMOTE_REPOSITORY" \
      RESTIC_PASSWORD_FILE="$RESTIC_PASSWORD_FILE" \
      restic forget --keep-last 3 --prune

    log "Removing dump file"
    rm -f "$FILE"

    log "Backup completed successfully"
  else
    error "Backup failed, keeping dump file"
    exit 1
  fi
}

main() {
  backup_gitea
}

main