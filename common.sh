#!/bin/bash

log() {
  echo -e "\n[+] $1"
}

error() {
  echo -e "\n[!] $1" >&2
}

success() {
  echo -e "\n[✓] $1"
}

load_env() {
  if [ ! -f ".env" ]; then
    error ".env file not found!"
    exit 1
  fi

  set -a
  source .env
  set +a
}

require_vars() {
  local missing=0

  for var in "$@"; do
    if [ -z "${!var:-}" ]; then
      error "Missing required variable: $var"
      missing=1
    fi
  done

  if [ "$missing" -eq 1 ]; then
    error "Exiting due to missing variables."
    exit 1
  fi
}