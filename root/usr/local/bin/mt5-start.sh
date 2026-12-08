#!/usr/bin/env bash
# language: bash, file: mt5-start.sh, target: linuxserver/baseimage-kasmvnc (Debian bookworm),
# runs inside the openbox desktop session (DISPLAY is inherited from the session)
#
# Initializes the Wine prefix on first run, installs MetaTrader 5 from the
# official MetaQuotes installer only when terminal64.exe is missing, then keeps
# the terminal running and respawns it if it exits.
set -u

WINEPREFIX="${WINEPREFIX:-/config/.wine}"
export WINEPREFIX
export WINEDEBUG="${WINEDEBUG:--all}"
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-mscoree,mshtml=}"
MT5_BIN="$WINEPREFIX/drive_c/Program Files/MetaTrader 5/terminal64.exe"
MT5_SETUP="$WINEPREFIX/drive_c/mt5setup.exe"
MT5_SETUP_URL="${MT5_SETUP_URL:-https://download.mql5.com/cdn/web/metaquotes.ltd/mt5/mt5setup.exe}"
MT5_INSTALL_TIMEOUT="${MT5_INSTALL_TIMEOUT:-1800}"
MT5_CMD_OPTIONS="${MT5_CMD_OPTIONS:-}"

log() { echo "[mt5] $(date '+%Y-%m-%d %H:%M:%S') $*"; }

wait_for_display() {
    local waited=0
    until ls /tmp/.X11-unix/X* >/dev/null 2>&1; do
        if [ "$waited" -ge 120 ]; then
            log "WARNING: no X display socket after ${waited}s, continuing anyway"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    log "X display ready"
}

init_prefix() {
    if [ ! -d "$WINEPREFIX" ]; then
        log "creating Wine prefix at $WINEPREFIX (first run, takes a minute)"
        wineboot -i || log "WARNING: wineboot returned $?"
        log "Wine prefix created"
    fi
}

install_mt5() {
    local attempt
    for attempt in 1 2 3; do
        log "downloading MT5 installer from MetaQuotes (attempt $attempt/3)"
        if ! curl -fsSL "$MT5_SETUP_URL" -o "$MT5_SETUP"; then
            log "download failed"
            sleep 10
            continue
        fi
        log "installing MT5 silently (timeout ${MT5_INSTALL_TIMEOUT}s)"
        # /auto = silent install, no GUI wizard
        timeout "$MT5_INSTALL_TIMEOUT" wine "$MT5_SETUP" /auto || log "installer exited with $?"
        rm -f "$MT5_SETUP"
        if [ -f "$MT5_BIN" ]; then
            log "MetaTrader 5 installed successfully"
            return 0
        fi
        log "terminal64.exe not found after install attempt $attempt"
        sleep 5
    done
    return 1
}

wait_for_display
init_prefix

if [ -f "$MT5_BIN" ]; then
    log "MetaTrader 5 already installed at $MT5_BIN"
else
    install_mt5 || { log "FATAL: MT5 installation failed after 3 attempts"; exit 1; }
fi

log "starting MetaTrader 5${MT5_CMD_OPTIONS:+ ($MT5_CMD_OPTIONS)}"
# shellcheck disable=SC2086
while true; do
    wine "$MT5_BIN" $MT5_CMD_OPTIONS
    log "terminal64.exe exited with code $?, respawning in 5s"
    sleep 5
done
