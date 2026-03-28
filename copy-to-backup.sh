#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"

load_env

require_vars \
  KNOWN_HOSTS_PATH \
  BACKUP_IP

ssh-keygen -f "$KNOWN_HOSTS_PATH" -R "$BACKUP_IP"

scp -P 22 .env root@$BACKUP_IP:/root/
scp -P 22 common.sh root@$BACKUP_IP:/root/
scp -P 22 setup-backup.sh root@$BACKUP_IP:/root/