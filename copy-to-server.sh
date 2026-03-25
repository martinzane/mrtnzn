#!/bin/bash

set -Eeuo pipefail
trap 'echo "[!] Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  KNOWN_HOSTS_PATH \
  DOMAIN 

ssh-keygen -f "$KNOWN_HOSTS_PATH" -R "$DOMAIN"

scp -P 22 .env root@$DOMAIN:/root/
scp -P 22 common.sh root@$DOMAIN:/root/
scp -P 22 pre-setup.sh root@$DOMAIN:/root/
scp -P 22 setup-vps.sh root@$DOMAIN:/root/
scp -P 22 setup-gitea.sh root@$DOMAIN:/root/