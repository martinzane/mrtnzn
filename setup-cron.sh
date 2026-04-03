#!/bin/bash

set -Eeuo pipefail
trap 'error "Error on line $LINENO"' ERR

source "./common.sh"
load_env

require_vars \
  USERNAME \
  MAIN_BASE_DIR

# Log location prefix
LOG_DIR="/home/$USERNAME"

# Service-specific settings
declare -A SERVICE_SCRIPTS
SERVICE_SCRIPTS["caddy"]="./backup-caddy.sh"

install_cron() {
    local service="$1"
    local mode="$2"

    local script="${SERVICE_SCRIPTS[$service]}"
    if [[ -z "$script" ]]; then
        error "Unknown service: $service"
        exit 1
    fi

    if [[ ! -f "$script" ]]; then
        error "Script for $service not found at $script"
        exit 1
    fi

    # Determine cron schedule
    local cron_schedule
    case "$mode" in
        prod)
            cron_schedule="0 2 * * 0" # weekly Sunday 2AM
            ;;
        test)
            cron_schedule="* * * * *" # every minute for testing
            ;;
        *)
            error "Unknown mode: $mode"
            exit 1
            ;;
    esac

    local log_file="$LOG_DIR/${service}-backup.log"
    local cron_cmd="$script >> $log_file 2>&1"

    # Install cron if not already present
    if crontab -l 2>/dev/null | grep -Fq "$script"; then
        log "Cron for $service already exists, skipping"
    else
        (crontab -l 2>/dev/null; echo "$cron_schedule $cron_cmd") | crontab -
        success "Cron installed for $service ($mode)"
    fi
}

main() {
    if [[ $# -lt 2 ]]; then
        echo "Usage: $0 <service> <mode: prod|test>"
        exit 1
    fi

    local service="$1"
    local mode="$2"

    install_cron "$service" "$mode"
}

main "$@"