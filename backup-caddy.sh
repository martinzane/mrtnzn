#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"
load_env

backup_caddy() {
  log "Starting caddy backup"
}

main() {
    backup_caddy
}

main