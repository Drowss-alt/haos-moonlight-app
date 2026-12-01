# syntax=docker/dockerfile:1
#
# HAOS Moonlight addon — Moonlight streaming client (Sunshine-compatible).
#
# Base: debian:bookworm-slim (Debian 12, arm64/aarch64 + amd64).
# moonlight-qt ships as a Debian/raspbian .deb, not in Alpine (HAOS standard) —
# debian:bookworm-slim gives us a close-enough base with the same package format.
#
# Moonlight key + apt source are installed inline (Cloudsmith's official
# repository) rather than running a remote setup script. The GPG key is
# downloaded and de-armored at build time — packages remain signed and
# verified by apt, with no shell-execution of remote code.
#

FROM debian:bookworm-slim

ARG RASPBIAN_CODENAME=bookworm
ARG DEBIAN_FRONTEND=noninteractive
ENV DEBIAN_FRONTEND=noninteractive

# Base system packages: DRM access, audio, monitoring, utilities.
# No X11 stack: moonlight-qt renders via native EGLFS direct-DRM (no DISPLAY).
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    xz-utils \
    procps \
    dbus \
    udev \
    libinput10 \
    libegl1 \
    libgl1-mesa-dri \
    fonts-dejavu-core \
    libpulse0 \
    pulseaudio-utils \
    libasound2 \
    libusb-0.1-4 \
    jq \
    && rm -rf /var/lib/apt/lists/*

# Add the official Cloudsmith Moonlight repository (raspbian codename) and
# install moonlight-qt. Only the package (and its signed repository metadata)
# is downloaded — no remote setup script is executed.
ARG MOONLIGHT_REPO_BASE_URL=https://dl.cloudsmith.io/public/moonlight-game-streaming/moonlight-qt/deb/raspbian
ARG MOONLIGHT_KEYRING_PATH=/usr/share/keyrings/moonlight-game-streaming-moonlight-qt-archive-keyring.gpg
RUN set -eux; \
    mkdir -p /usr/share/keyrings /etc/apt/sources.list.d; \
    curl -1sLf "https://dl.cloudsmith.io/public/moonlight-game-streaming/moonlight-qt/gpg.2F6AE14E1C660D44.key" \
        | gpg --dearmor > "${MOONLIGHT_KEYRING_PATH}"; \
    chmod 0644 "${MOONLIGHT_KEYRING_PATH}"; \
    { \
      echo "deb [signed-by=${MOONLIGHT_KEYRING_PATH}] ${MOONLIGHT_REPO_BASE_URL} ${RASPBIAN_CODENAME} main"; \
    } > /etc/apt/sources.list.d/moonlight-game-streaming-moonlight-qt.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends moonlight-qt; \
    rm -rf /var/lib/apt/lists/*

# Copy the addon's own files.
COPY run.sh /usr/local/bin/moonlight-run

RUN chmod +x /usr/local/bin/moonlight-run

# Not documented as a service: HAOS manages the container via `startup: application`.
CMD ["/usr/local/bin/moonlight-run"]
