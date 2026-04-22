#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  GITEA_DIR \
  RESTIC_REPOSITORY \
  RESTIC_REMOTE_REPOSITORY \
  RESTIC_PASSWORD

backup_gitea() {
  log "Starting gitea backup"
  
  # Create gitea dump
  docker exec -u git -w /data gitea gitea dump -c /data/gitea/conf/app.ini
  
  # Get latest dump file
  FILE=$(ls -t "$GITEA_DIR"/data/gitea-dump-*.zip | head -n 1)

  log "Latest dump: $FILE"

  if [ -z "$FILE" ]; then
    error "No dump file found!"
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