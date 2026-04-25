#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

load_env

require_vars \
  ENVIRONMENT \
  USERNAME \
  DOMAIN \
  CADDY_DIR \
  CADDY_EMAIL

case "$ENVIRONMENT" in
  production|staging)
    log "Environment: $ENVIRONMENT"
    ;;
  *)
    error "ENVIRONMENT must be 'production' or 'staging'"
    ;;
esac

create_directories() {
  log "Creating directories"

  mkdir -p "$CADDY_DIR"
  chown -R "$USERNAME:$USERNAME" "$CADDY_DIR"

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

  cat > "$CADDY_DIR/docker-compose.yml" <<EOF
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

  ACME_CA=""

  if [[ "$ENVIRONMENT" == "staging" ]]; then
    ACME_CA="  acme_ca https://acme-staging-v02.api.letsencrypt.org/directory"
    log "Using Let's Encrypt STAGING CA"
  else
    log "Using Let's Encrypt PRODUCTION CA"
  fi

  cat > "$CADDY_DIR/Caddyfile" <<EOF
{
  email ${CADDY_EMAIL}
${ACME_CA}
}

# Import all service configs
import /etc/caddy/sites/*
EOF

  mkdir -p "$CADDY_DIR/sites"

  success "Caddyfile created"
}

launch_caddy() {
  log "Starting Caddy"

  cd "$CADDY_DIR"
  docker compose up -d

  success "Caddy running"
}

main() {
  log "Setting up Caddy"
  create_directories
  create_network
  write_docker_compose
  write_caddyfile
  launch_caddy
}

main