#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"
load_env

backup_gitea() {
  log "Starting gitea backup"
}

main() {
    backup_gitea
}

main