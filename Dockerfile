# syntax=docker/dockerfile:1
# image: MetaTrader 5 on Wine 10 + KasmVNC, target: linuxserver baseimage-kasmvnc (Debian bookworm)
# platform pinned: WineHQ ships amd64/i386 debs for bookworm only (no arm64)
# hadolint ignore=DL3029
FROM --platform=linux/amd64 ghcr.io/linuxserver/baseimage-kasmvnc:debianbookworm

ARG DEBIAN_FRONTEND=noninteractive
# Wine pinned to the last 10.x stable published in the WineHQ repo.
# Wine 11 makes MT5 show the false "A debugger has been found running in your
# system" popup; 10.0.x does not. Do not bump past 10.x.
ARG WINE_VERSION=10.0.0.0~bookworm-1

LABEL org.opencontainers.image.title="MetaTrader 5 (Wine 10 + KasmVNC)" \
      org.opencontainers.image.description="MetaTrader 5 running under Wine 10.0.0.0 in a KasmVNC web desktop. Wine is held on 10.x because Wine 11 triggers the MT5 'debugger found' popup." \
      org.opencontainers.image.source="https://github.com/blazysoftware/easypanel-mt5"

ENV TITLE=MetaTrader5 \
    WINEPREFIX=/config/.wine \
    WINEDEBUG=-all \
    WINEDLLOVERRIDES=mscoree,mshtml= \
    MT5_SETUP_URL=https://download.mql5.com/cdn/web/metaquotes.ltd/mt5/mt5setup.exe \
    MT5_SETUP_WAIT=3600

# --install-recommends on wine is intentional: it pulls fonts-wine, needed for MT5 text rendering
# hadolint ignore=DL3008,DL3015
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        wget \
    && mkdir -p /etc/apt/keyrings \
    && chmod 755 /etc/apt/keyrings \
    && wget -qO /etc/apt/keyrings/winehq-archive.key https://dl.winehq.org/wine-builds/winehq.key \
    && echo "deb [signed-by=/etc/apt/keyrings/winehq-archive.key] https://dl.winehq.org/wine-builds/debian bookworm main" > /etc/apt/sources.list.d/winehq.list \
    && dpkg --add-architecture i386 \
    && apt-get update \
    && apt-get install -y --install-recommends --allow-downgrades \
        winehq-stable="${WINE_VERSION}" \
        wine-stable="${WINE_VERSION}" \
        wine-stable-amd64="${WINE_VERSION}" \
        wine-stable-i386="${WINE_VERSION}" \
    && apt-mark hold winehq-stable wine-stable wine-stable-amd64 wine-stable-i386 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY root/ /
RUN chmod +x /usr/local/bin/mt5-start.sh

VOLUME /config

# KasmVNC web desktop (http) and secure websocket (https)
EXPOSE 3000 3001

HEALTHCHECK --interval=30s --timeout=5s --start-period=600s --retries=5 \
    CMD ["bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/3000"]
