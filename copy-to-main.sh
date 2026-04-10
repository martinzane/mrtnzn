#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"

load_env

require_vars \
  KNOWN_HOSTS_PATH \
  DOMAIN 

ssh-keygen -f "$KNOWN_HOSTS_PATH" -R "$DOMAIN"

scp -P 22 .env common.sh setup-main.sh setup-caddy.sh setup-gitea.sh setup-restic.sh backup-caddy.sh backup-gitea.sh root@$DOMAIN:/root/