#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"

load_env

require_vars \
  KNOWN_HOSTS_PATH \
  DOMAIN 

ssh-keygen -f "$KNOWN_HOSTS_PATH" -R "$DOMAIN"

scp -P 22 .env root@$DOMAIN:/root/
scp -P 22 common.sh root@$DOMAIN:/root/
scp -P 22 setup-main.sh root@$DOMAIN:/root/
scp -P 22 setup-gitea.sh root@$DOMAIN:/root/