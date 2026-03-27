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
      - GITEA__APP_NAME="Git | ${DOMAIN}"
      - GITEA__database__DB_TYPE=postgres
      - GITEA__database__HOST=db:5432
      - GITEA__database__NAME=${GITEA_DB_NAME}
      - GITEA__database__USER=${GITEA_DB_USER}
      - GITEA__database__PASSWD=${GITEA_DB_PASSWORD}
      - GITEA__server__ROOT_URL=https://${GITEA_DOMAIN}/
      - GITEA__server__DOMAIN=${GITEA_DOMAIN}
      - GITEA__server__SSH_PORT=${GITEA_SSH_PORT}
      - GITEA__security__INSTALL_LOCK=true
      - GITEA__security__LOGIN_REMEMBER_DAYS=1
      - GITEA__service__DISABLE_REGISTRATION=true
      - GITEA__service__REQUIRE_SIGNIN_VIEW=true
      - GITEA__service__DEFAULT_KEEP_EMAIL_PRIVATE=true
      - GITEA__repository__DEFAULT_PRIVATE=true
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

    success "docker-compose created"
}

write_caddyfile() {
    log "Writing Caddyfile"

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

    success "Caddyfile created"
}

launch_containers() {
    log "Starting containers"

    cd "$BASE_DIR/gitea"
    docker compose up -d

    success "Containers running"
}

create_gitea_admin_user() {
    log "Creating Gitea admin user"

    # Wait a few seconds to ensure Gitea is ready
    sleep 10

    # Prompt interactively for credentials
    read -rp "Enter Gitea admin username: " GITEA_ADMIN_USER
    read -rsp "Enter Gitea admin password: " GITEA_ADMIN_PASSWORD
    echo
    read -rp "Enter Gitea admin email: " GITEA_ADMIN_EMAIL

    if [[ -z "$GITEA_ADMIN_USER" || -z "$GITEA_ADMIN_PASSWORD" || -z "$GITEA_ADMIN_EMAIL" ]]; then
        error "All fields are required. Exiting."
    fi

    # Run as the git user inside the container (not root)
    if docker exec -u git gitea gitea admin user list | grep -q "^${GITEA_ADMIN_USER}\b"; then
        log "Admin user '${GITEA_ADMIN_USER}' already exists, skipping"
    else
        docker exec -u git gitea gitea admin user create \
            --username "$GITEA_ADMIN_USER" \
            --password "$GITEA_ADMIN_PASSWORD" \
            --email "$GITEA_ADMIN_EMAIL" \
            --admin \
            --must-change-password=false
        success "Admin user '${GITEA_ADMIN_USER}' created"
    fi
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
    create_gitea_admin_user
    final_message
}

main