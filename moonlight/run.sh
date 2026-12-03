#!/bin/bash
# shellcheck shell=bash
################################################################################
# App: Moonlight (HAOS kiosk-like)
# File: run.sh
#
# Reads the options the Supervisor writes to /data/options.json, then:
#     - Start udev (best-effort)
#     - Log the DRM video cards (moonlight-qt auto-detects the display-capable card)
#     - Launch moonlight-qt in a restart loop (EGLFS, native direct-DRM)
################################################################################
set -euo pipefail

OPTIONS_FILE="/data/options.json"

log_info()    { echo "[moonlight] $*"; }
log_warning() { echo "[moonlight] WARN: $*" >&2; }
log_error()   { echo "[moonlight] ERROR: $*" >&2; }

log_info "######## Starting Moonlight (EGLFS) ########"
log_info "$(date) [Version: 1.0.3]"
log_info "$(uname -a)"

#### Clean up on exit:
cleanup() {
    local exit_code=$?
    log_info "Cleaning up and exiting..."
    jobs -p | xargs -r kill 2>/dev/null || true
    exit "$exit_code"
}
trap cleanup HUP INT QUIT ABRT TERM EXIT

################################################################################
#### Variables

################################################################################
#### Read config variables from /data/options.json
get_opt() {
    local key="$1" def="${2:-}"
    local v
    v=$(jq -r --arg k "$key" '.[$k]' "$OPTIONS_FILE" 2>/dev/null)
    if [ -z "$v" ] || [ "$v" = "null" ]; then
        v="$def"
    fi
    printf '%s' "$v"
}

if [ ! -f "$OPTIONS_FILE" ]; then
    log_error "Options file missing: $OPTIONS_FILE"
    exit 1
fi

MODE=$(get_opt mode "stream")
HOST=$(get_opt host "")
APP=$(get_opt app "Desktop")
FULLSCREEN=$(get_opt fullscreen "true")
RESOLUTION=$(get_opt resolution "")
AUTO_RESTART=$(get_opt auto_restart "true")
RESTART_DELAY=$(get_opt restart_delay "3")

log_info "MODE=$MODE HOST=$HOST APP=$APP FULLSCREEN=$FULLSCREEN RESOLUTION=$RESOLUTION AUTO_RESTART=$AUTO_RESTART RESTART_DELAY=$RESTART_DELAY"

case "$MODE" in
    stream|pair) ;;
    *) log_error "'mode' must be 'stream' or 'pair'"; exit 1 ;;
esac

# Validate required config
if [ -z "$HOST" ]; then
    log_error "Error: 'host' must be set in the app configuration"
    exit 1
fi
if [ "$AUTO_RESTART" = "true" ] && ! [[ "$RESTART_DELAY" =~ ^[0-9]+$ ]]; then
    log_error "Error: 'restart_delay' must be a non-negative integer"
    exit 1
fi

################################################################################
### Environment — EGLFS (no X server, no DISPLAY, native direct-DRM)
export NO_AT_BRIDGE=1
export GTK_USE_PORTAL=0
export GIO_USE_VFS=local
export DBUS_SESSION_BUS_TIMEOUT=5000
# Leave QT_QPA_PLATFORM unset: Moonlight selects EGLFS itself without X11/Wayland.
# Pre-setting it bypasses Moonlight's workaround for render-only DRM cards.

#### Start udev (best-effort — on HAOS the host udev already manages /dev)
log_info "Starting udev daemon and (re-)triggering..."
if command -v udevd >/dev/null 2>&1; then
    # Standalone udev (e.g. Alpine): udevd --daemon
    udevd --daemon 2>/dev/null || log_warning "Failed to start udevd"
elif [ -x /lib/systemd/systemd-udevd ]; then
    # Debian bookworm: daemon is /lib/systemd/systemd-udevd (no --daemon flag)
    /lib/systemd/systemd-udevd >/dev/null 2>&1 &
    sleep 1
    log_info "Started udev daemon (systemd-udevd)"
else
    log_warning "No udev daemon available; input devices may not work"
fi
udevadm trigger 2>/dev/null || log_warning "Failed to trigger udev, input devices may not work"
udevadm settle --timeout=10 2>/dev/null || true

#### Show DRM video cards (moonlight-qt auto-detects the display-capable card
#### via getDrmCardOverride() — the card whose connector has a display attached;
#### kept purely informational, no card is forced)
log_info "DRM video cards:"
find /dev/dri/ -maxdepth 1 -type c -name 'card[0-9]*' 2>/dev/null | sed 's/^/  /'
if [ -z "$(find /dev/dri/ -maxdepth 1 -type c -name 'card[0-9]*' 2>/dev/null)" ]; then
    log_error "No DRM video cards detected. Exiting."
    exit 1
fi

# Keep Moonlight's QSettings identity and paired hosts across app rebuilds.
export XDG_CONFIG_HOME=/data/moonlight-config
install -d -m 0700 -- "$XDG_CONFIG_HOME"

if [ "$MODE" = pair ]; then
    log_info "Starting Sunshine pairing; enter the PIN shown on the HDMI screen."
    moonlight-qt pair "$HOST"
    exit 0
fi

#### Build moonlight-qt command
MOONLIGHT_ARGS=()
if [ -n "$FULLSCREEN" ] && [ "$FULLSCREEN" != "false" ]; then
    MOONLIGHT_ARGS+=("--display-mode" "fullscreen")
fi
if [ -n "$RESOLUTION" ]; then
    MOONLIGHT_ARGS+=("--resolution" "$RESOLUTION")
fi
MOONLIGHT_ARGS+=("stream" "$HOST" "$APP")

log_info "Launching: moonlight-qt ${MOONLIGHT_ARGS[*]}"

#### Restart loop
restart_delay="${RESTART_DELAY:-3}"
while true; do
    log_info "Launching moonlight-qt..."
    if moonlight-qt "${MOONLIGHT_ARGS[@]}"; then
        log_info "moonlight-qt exited cleanly"
        break
    else
        exit_code=$?
        log_warning "moonlight-qt exited with code $exit_code"
    fi
    if [ "$AUTO_RESTART" != "true" ]; then
        log_error "auto_restart is disabled; exiting"
        exit "$exit_code"
    fi
    log_info "Restarting moonlight-qt in ${restart_delay}s..."
    sleep "$restart_delay"
done

#### After exit, moonlight-qt (and any udev daemon) are cleaned up by the trap
