#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"

load_env

require_vars \
  MAIN_BASE_DIR \
  DOMAIN \
  CADDY_USER \
  CADDY_EMAIL

create_system_user() {
  log "Creating Caddy user"

  if id -u "$CADDY_USER" &>/dev/null; then
    error "User exists, skipping"
  else
    useradd --system --shell /usr/sbin/nologin --create-home "$CADDY_USER"
    success "User created"
  fi
}

create_directories() {
  log "Creating directories"

  mkdir -p "$MAIN_BASE_DIR/caddy"

  chown -R "$CADDY_USER:$CADDY_USER" "$MAIN_BASE_DIR/caddy"

  success "Directories ready"
}

create_network() {
  log "Creating shared Docker network"

  if docker network ls | grep -q "web"; then
    error "Network exists, skipping"
  else
    docker network create web
    success "Network created"
  fi
}

write_docker_compose() {
  log "Writing docker-compose"

  cat > "$MAIN_BASE_DIR/caddy/docker-compose.yml" <<EOF
services:
  caddy:
    image: caddy:2
    container_name: caddy
    restart: always
    security_opt:
      - no-new-privileges:true
    ports:
      - "80:80"
      - "443:443"
    networks:
      - web
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile
      - ./sites:/etc/caddy/sites
      - caddy_data:/data
      - caddy_config:/config

networks:
  web:
    external: true

volumes:
  caddy_data:
  caddy_config:
EOF

  success "docker-compose created"
}

write_caddyfile() {
  log "Writing base Caddyfile"

  cat > "$MAIN_BASE_DIR/caddy/Caddyfile" <<EOF
{
  email ${CADDY_EMAIL}
}

# Import all service configs
import /etc/caddy/sites/*
EOF

  mkdir -p "$MAIN_BASE_DIR/caddy/sites"

  success "Caddyfile created"
}

launch_caddy() {
  log "Starting Caddy"

  cd "$MAIN_BASE_DIR/caddy"
  docker compose up -d

  success "Caddy running"
}

main() {
  log "Setting up Caddy"
  create_system_user
  create_directories
  create_network
  write_docker_compose
  write_caddyfile
  launch_caddy
}

main