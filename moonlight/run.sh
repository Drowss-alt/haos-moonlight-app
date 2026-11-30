#!/usr/bin/with-contenv bashio
# shellcheck shell=bash
################################################################################
# Add-on: Moonlight (HAOS kiosk-like)
# File: run.sh
#
# Code does the following:
#     - Import and sanity-check the following variables from HA/config.yaml
#         HOST
#         APP
#         FULLSCREEN
#         RESOLUTION
#         SCALE
#         AUTO_RESTART
#         RESTART_DELAY
#
#     - Start udev
#     - Log the DRM video cards (moonlight-qt auto-detects the display-capable card)
#     - Launch moonlight-qt in a restart loop (EGLFS, native direct-DRM)
################################################################################
echo "."  # Almost blank line (Note totally blank or white space lines are swallowed)
printf '%*s\n' 80 '' | tr ' ' '#'  # Separator
bashio::log.info "######## Starting Moonlight (EGLFS) ########"
bashio::log.info "$(date) [Version: ${ADDON_VERSION:-1.0.0}]"
bashio::log.info "$(uname -a)"

#### Clean up on exit:
cleanup() {
    local exit_code=$?
    bashio::log.info "Cleaning up and exiting..."
    jobs -p | xargs -r kill
    exit "$exit_code"
}
trap cleanup HUP INT QUIT ABRT TERM EXIT

################################################################################
#### Variables

################################################################################
#### Get config variables from HA add-on
load_config_var() {
    local VAR_NAME="$1"
    local DEFAULT="${2:-}"

    local VALUE
    if declare -p "$VAR_NAME" >/dev/null 2>&1; then
        VALUE="${!VAR_NAME}"
    elif bashio::config.exists "${VAR_NAME,,}"; then
        VALUE="$(bashio::config "${VAR_NAME,,}")"
    else
        bashio::log.warning "Unknown config key: ${VAR_NAME,,}"
    fi

    if [ "$VALUE" = "null" ] || [ -z "$VALUE" ]; then
        bashio::log.warning "Config key '${VAR_NAME,,}' unset, setting to default: '$DEFAULT'"
        VALUE="$DEFAULT"
    fi

    printf -v "$VAR_NAME" '%s' "$VALUE"
    eval "export $VAR_NAME"

    bashio::log.info "$VAR_NAME=$VALUE"
}

load_config_var HOST
load_config_var APP "Desktop"
load_config_var FULLSCREEN true
load_config_var RESOLUTION ""
load_config_var SCALE ""
load_config_var AUTO_RESTART true
load_config_var RESTART_DELAY 3

# Validate required config
if [ -z "$HOST" ]; then
    bashio::log.error "Error: 'host' must be set in the add-on configuration"
    exit 1
fi
if [ "$AUTO_RESTART" = "true" ] && ! [[ "$RESTART_DELAY" =~ ^[0-9]+$ ]]; then
    bashio::log.error "Error: 'restart_delay' must be a non-negative integer"
    exit 1
fi

################################################################################
### Environment — EGLFS (no X server, no DISPLAY, native direct-DRM)
export NO_AT_BRIDGE=1
export GTK_USE_PORTAL=0
export GIO_USE_VFS=local
export DBUS_SESSION_BUS_TIMEOUT=5000
export QT_QPA_PLATFORM="eglfs"

#### Start udev (best-effort — on HAOS the host udev already manages /dev)
bashio::log.info "Starting udev daemon and (re-)triggering..."
if command -v udevd >/dev/null 2>&1; then
    # Standalone udev (e.g. Alpine): udevd --daemon
    udevd --daemon 2>/dev/null || bashio::log.warning "Failed to start udevd"
elif [ -x /lib/systemd/systemd-udevd ]; then
    # Debian bookworm: daemon is /lib/systemd/systemd-udevd (no --daemon flag)
    /lib/systemd/systemd-udevd >/dev/null 2>&1 &
    sleep 1
    bashio::log.info "Started udev daemon (systemd-udevd)"
else
    bashio::log.warning "No udev daemon available; input devices may not work"
fi
udevadm trigger 2>/dev/null || bashio::log.warning "Failed to trigger udev, input devices may not work"
udevadm settle --timeout=10 2>/dev/null

#### Show DRM video cards (moonlight-qt auto-detects the display-capable card
#### via getDrmCardOverride() — the card whose connector has a display attached;
#### kept purely informational, no card is forced)
bashio::log.info "DRM video cards:"
find /dev/dri/ -maxdepth 1 -type c -name 'card[0-9]*' 2>/dev/null | sed 's/^/  /'
if [ -z "$(find /dev/dri/ -maxdepth 1 -type c -name 'card[0-9]*' 2>/dev/null)" ]; then
    bashio::log.error "No DRM video cards detected. Exiting.."
    exit 1
fi

#### Build moonlight-qt command
MOONLIGHT_ARGS=()
if [ -n "$FULLSCREEN" ] && [ "$FULLSCREEN" != "false" ]; then
    MOONLIGHT_ARGS+=("--fullscreen")
fi
if [ -n "$RESOLUTION" ]; then
    MOONLIGHT_ARGS+=("--resolution" "$RESOLUTION")
fi
if [ -n "$SCALE" ]; then
    MOONLIGHT_ARGS+=("--scale" "$SCALE")
fi
MOONLIGHT_ARGS+=("stream" "$HOST" "$APP")

bashio::log.info "Launching: moonlight-qt ${MOONLIGHT_ARGS[*]}"

#### Restart loop
restart_delay="${RESTART_DELAY:-3}"
while true; do
    bashio::log.info "Launching moonlight-qt..."
    if moonlight-qt "${MOONLIGHT_ARGS[@]}"; then
        bashio::log.info "moonlight-qt exited cleanly"
        break
    else
        exit_code=$?
        bashio::log.warning "moonlight-qt exited with code $exit_code"
    fi
    if [ "$AUTO_RESTART" != "true" ]; then
        bashio::log.error "auto_restart is disabled; exiting"
        exit "$exit_code"
    fi
    bashio::log.info "Restarting moonlight-qt in ${restart_delay}s..."
    sleep "$restart_delay"
done

#### After exit, moonlight-qt (and any udev daemon) are cleaned up by the trap
