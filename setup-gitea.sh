#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  BASE_DIR \
  DOMAIN \
  GITEA_USER \
  GITEA_DOMAIN \
  GITEA_HTTP_PORT \
  GITEA_SSH_PORT \
  GITEA_DB_USER \
  GITEA_DB_PASSWORD \
  GITEA_DB_NAME

create_system_user() {
    log "Creating system user"

    if id -u "$GITEA_USER" &>/dev/null; then
        error "User exists, skipping"
    else
        useradd --system --shell /usr/sbin/nologin --create-home "$GITEA_USER"
        success "User created"
    fi
}

create_directories() {
    log "Creating directories"

    mkdir -p "$BASE_DIR/gitea/data" "$BASE_DIR/gitea/config" "$BASE_DIR/gitea/log"
    mkdir -p "$BASE_DIR/gitea/postgres"
    mkdir -p "$BASE_DIR/caddy"

    chown -R "$GITEA_USER:$GITEA_USER" "$BASE_DIR/gitea" "$BASE_DIR/caddy"
    
    success "Directories ready"
}

get_uid_gid() {
  log "Fetching UID/GID"
  GITEA_UID=$(id -u "$GITEA_USER")
  GITEA_GID=$(id -g "$GITEA_USER")
  success "UID/GID resolved"
}

write_docker_compose() {
    log "Writing docker-compose"

    cat > "$BASE_DIR/gitea/docker-compose.yml" <<EOF
# (unchanged)
EOF

    success "docker-compose created"
}

write_caddyfile() {
    log "Writing Caddyfile"

    cat > "$BASE_DIR/caddy/Caddyfile" <<EOF
# (unchanged)
EOF

    success "Caddyfile created"
}

launch_containers() {
    log "Starting containers"

    cd "$BASE_DIR/gitea"
    docker compose up -d

    success "Containers running"
}

final_message() {
    log "Setup complete"
    echo "Access: https://$GITEA_DOMAIN"
    echo "SSH port: $GITEA_SSH_PORT"
    echo "Manage: cd $BASE_DIR/gitea && docker compose <cmd>"
    success "Gitea ready"
}

main() {
    log "Starting Gitea setup"
    create_system_user
    create_directories
    get_uid_gid
    write_docker_compose
    write_caddyfile
    launch_containers
    final_message
}

main