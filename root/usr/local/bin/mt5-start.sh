#!/usr/bin/env bash
# language: bash, file: mt5-start.sh, target: linuxserver/baseimage-kasmvnc (Debian bookworm),
# runs inside the openbox desktop session (DISPLAY is inherited from the session)
#
# Flow (video-style manual install):
#   1. initialize the Wine prefix on first run
#   2. if terminal64.exe is missing: download the official MetaQuotes installer
#      and OPEN ITS WIZARD on the desktop; the user completes the install by hand
#   3. once terminal64.exe exists, keep the terminal running and respawn it on exit
set -u

WINEPREFIX="${WINEPREFIX:-/config/.wine}"
export WINEPREFIX
export WINEDEBUG="${WINEDEBUG:--all}"
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-mscoree,mshtml=}"
MT5_BIN="$WINEPREFIX/drive_c/Program Files/MetaTrader 5/terminal64.exe"
MT5_SETUP="$WINEPREFIX/drive_c/mt5setup.exe"
MT5_SETUP_URL="${MT5_SETUP_URL:-https://download.mql5.com/cdn/web/metaquotes.ltd/mt5/mt5setup.exe}"
MT5_SETUP_WAIT="${MT5_SETUP_WAIT:-3600}"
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
    # MT5 build 6283+ (2026-10-18 update) false-detects stock Wine as a debugger
    # unless the prefix reports Windows 11. Force win11 before anything runs.
    wine reg add "HKCU\\Software\\Wine" /v Version /t REG_SZ /d win11 /f >/dev/null 2>&1 \
        || winecfg -v win11 >/dev/null 2>&1 \
        || log "WARNING: could not set prefix version to win11"
}

terminal_running() {
    pgrep -f "terminal64" >/dev/null 2>&1
}

# wine runs niced: when MT5 redraws a heavy chart (e.g. XAUUSD full history)
# the CPU storm must never starve the X server, or the desktop freezes
run_wine() {
    nice -n 10 "$@"
}

open_installer_and_wait() {
    if [ ! -f "$MT5_SETUP" ]; then
        log "downloading MT5 installer from MetaQuotes"
        curl -fsSL "$MT5_SETUP_URL" -o "$MT5_SETUP" || { log "FATAL: download failed"; return 1; }
    fi
    log "opening MT5 installer wizard on the desktop"
    log "ACTION NEEDED: complete the install inside the wizard (like the video). This waits ${MT5_SETUP_WAIT}s for terminal64.exe."
    run_wine wine "$MT5_SETUP" &
    local waited=0
    while [ ! -f "$MT5_BIN" ]; do
        if [ "$waited" -ge "$MT5_SETUP_WAIT" ]; then
            log "FATAL: terminal64.exe did not appear within ${MT5_SETUP_WAIT}s"
            return 1
        fi
        sleep 5
        waited=$((waited + 5))
    done
    log "terminal64.exe detected — install complete"
    # the MetaQuotes wizard auto-launches the terminal when it finishes; give it room
    sleep 30
    rm -f "$MT5_SETUP"
    return 0
}
wait_for_display
init_prefix

if [ -f "$MT5_BIN" ]; then
    log "MetaTrader 5 already installed at $MT5_BIN"
elif terminal_running; then
    log "installer/terminal already running from a previous session"
else
    open_installer_and_wait || { log "FATAL: MT5 was not installed"; exit 1; }
fi

log "starting MetaTrader 5${MT5_CMD_OPTIONS:+ ($MT5_CMD_OPTIONS)}"
# shellcheck disable=SC2086
while true; do
    if ! terminal_running; then
        run_wine wine "$MT5_BIN" $MT5_CMD_OPTIONS
        log "terminal64.exe exited with code $?, respawning in 5s"
        sleep 5
    fi
    sleep 5
done
