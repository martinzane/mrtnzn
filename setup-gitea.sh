#!/bin/bash

set -Eeuo pipefail
trap 'echo "[!] Error on line $LINENO"' ERR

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
    log "Creating system user '$GITEA_USER' (no login)..."

    if id -u "$GITEA_USER" &>/dev/null; then
        echo "[!] User $GITEA_USER already exists, skipping..."
    else
        useradd --system --shell /usr/sbin/nologin --create-home "$GITEA_USER"
        echo "[+] User $GITEA_USER created."
    fi
}

create_directories() {
    log "Creating service directories under $BASE_DIR..."
    
    # Gitea
    mkdir -p "$BASE_DIR/gitea/data" "$BASE_DIR/gitea/config" "$BASE_DIR/gitea/log"
    # PostgreSQL
    mkdir -p "$BASE_DIR/gitea/postgres"
    # Caddy
    mkdir -p "$BASE_DIR/caddy"

    # Set ownership to service user
    chown -R "$GITEA_USER:$GITEA_USER" "$BASE_DIR/gitea" "$BASE_DIR/caddy"
    
    log "Directories created and ownership set to $GITEA_USER."
}

get_uid_gid() {
  GITEA_UID=$(id -u "$GITEA_USER")
  GITEA_GID=$(id -g "$GITEA_USER")
}

write_docker_compose() {
    log "Creating docker-compose.yml for Gitea + PostgreSQL + Caddy..."
    
    cat > "$BASE_DIR/gitea/docker-compose.yml" <<EOF
networks:
  gitea:
    external: false

services:
  server:
    image: docker.gitea.com/gitea:1.25.5
    container_name: gitea
    environment:
      - USER_UID=${GITEA_UID}
      - USER_GID=${GITEA_GID}
      - GITEA__database__DB_TYPE=postgres
      - GITEA__database__HOST=db:5432
      - GITEA__database__NAME=${GITEA_DB_NAME}
      - GITEA__database__USER=${GITEA_DB_USER}
      - GITEA__database__PASSWD=${GITEA_DB_PASSWORD}
      - GITEA__server__ROOT_URL=https://${GITEA_DOMAIN}/
      - GITEA__server__DOMAIN=${GITEA_DOMAIN}
      - GITEA__server__SSH_PORT=${GITEA_SSH_PORT}
    restart: always
    security_opt:
      - no-new-privileges:true
    networks:
      - gitea
    volumes:
      - ./data:/data
      - /etc/timezone:/etc/timezone:ro
      - /etc/localtime:/etc/localtime:ro
    ports:
      - "${GITEA_SSH_PORT}:22"
    depends_on:
      - db

  db:
    image: postgres:14
    container_name: gitea-db
    restart: always
    security_opt:
      - no-new-privileges:true
    environment:
      - POSTGRES_USER=${GITEA_DB_USER}
      - POSTGRES_PASSWORD=${GITEA_DB_PASSWORD}
      - POSTGRES_DB=${GITEA_DB_NAME}
    networks:
      - gitea
    volumes:
      - ./postgres:/var/lib/postgresql/data

  caddy:
    image: caddy:2
    container_name: caddy
    security_opt:
      - no-new-privileges:true
    ports:
      - "80:80"
      - "443:443"
    networks:
      - gitea
    volumes:
      - ../caddy/Caddyfile:/etc/caddy/Caddyfile
      - caddy_data:/data
      - caddy_config:/config
    restart: always

volumes:
  caddy_data:
  caddy_config:
EOF
}

write_caddyfile() {
    log "Creating Caddyfile for automatic HTTPS..."
    
    cat > "$BASE_DIR/caddy/Caddyfile" <<EOF
${GITEA_DOMAIN} {
    reverse_proxy server:${GITEA_HTTP_PORT}
    tls ${GITEA_USER}@${DOMAIN} {
        ca https://acme-staging-v02.api.letsencrypt.org/directory
    }
    log {
        output file /var/log/caddy/access.log
    }
}
EOF
}

launch_containers() {
    log "Launching containers via Docker Compose..."
    
    cd "$BASE_DIR/gitea"
    docker compose up -d
}

print_final_message() {
    log "Gitea setup complete!"
    echo "Access your Gitea instance at:"
    echo "  https://$GITEA_DOMAIN"
    echo ""
    echo "SSH clone URLs will use port $GITEA_SSH_PORT"
    echo "Example:"
    echo "  git clone ssh://git@$GITEA_DOMAIN:$GITEA_SSH_PORT/username/repo.git"
    echo ""
    echo "Manage containers with:"
    echo "  cd $BASE_DIR/gitea && docker compose <command>"
}

main() {
    create_system_user
    create_directories
    get_uid_gid
    write_docker_compose
    write_caddyfile
    launch_containers
    print_final_message
}

main