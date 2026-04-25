#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"

usage() {
  echo "Usage: $0 [main|backup]"
  exit 1
}

[[ $# -ne 1 ]] && usage

TARGET="$1"

load_env

case "$TARGET" in
  backup)
    require_vars KNOWN_HOSTS_PATH BACKUP_IP

    log "Copying files to backup server ($BACKUP_IP)"

    ssh-keygen -f "$KNOWN_HOSTS_PATH" -R "$BACKUP_IP"

    FILES=(
      .env
      common.sh
      setup-backup.sh
    )

    DEST="root@$BACKUP_IP:/root/"

    NEXT_CMD="chmod 700 .env common.sh setup-backup.sh"
    ;;

  main)
    require_vars KNOWN_HOSTS_PATH DOMAIN

    log "Copying files to main server ($DOMAIN)"

    ssh-keygen -f "$KNOWN_HOSTS_PATH" -R "$DOMAIN"

    FILES=(
      .env
      common.sh
      setup-main.sh
      setup-caddy.sh
      setup-gitea.sh
      setup-restic.sh
      backup-gitea.sh
      setup-backup-service-gitea.sh
    )

    DEST="root@$DOMAIN:/root/"

    NEXT_CMD="chmod 700 .env common.sh setup-main.sh setup-caddy.sh setup-gitea.sh setup-restic.sh backup-gitea.sh setup-backup-service-gitea.sh"
    ;;

  *)
    usage
    ;;
esac

scp -P 22 "${FILES[@]}" "$DEST"

success "Files copied successfully"

echo
echo "👉 Run this on the server:"
echo "$NEXT_CMD"
echo