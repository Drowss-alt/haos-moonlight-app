# Moonlight HAOS Addon

Moonlight streaming client (Sunshine-compatible) for the Raspberry Pi running
Home Assistant OS. The Pi becomes a fullscreen kiosk display + audio client;
the Sunshine host PC is controlled directly.

## Architecture

- **Base image:** `debian:bookworm-slim` (arm64) — Moonlight ships as .deb, not Alpine
- **Moonlight source:** official Cloudsmith repository (signed, via GPG keyring)
- **Display:** EGLFS direct-DRM (no X server) → Pi HDMI, DRM/KMS card auto-detected by moonlight-qt
- **Audio:** PulseAudio (addon `audio: true`)

## Building the image

The addon must be built for **linux/arm64** — the moonlight-qt repository only
publishes arm64/armhf packages (no amd64).

```bash
# From the addon directory (moonlight/)
docker build --platform linux/arm64 -t moonlight-haos:1.0.0 .
```

Or from the repository root:

```bash
docker build --platform linux/arm64 -t moonlight-haos:1.0.0 ./moonlight
```

## Installing on the Pi (HAOS 2026.11+)

1. Push the repo to GitHub.
2. On the Pi, go to **Settings → Apps → Repositories** and add the repo URL:
   `https://github.com/Drowss-alt/haos-moonlight-app`
3. Install the "Moonlight" app and set the config:

```yaml
host: "192.168.1.50"   # your Sunshine PC
app: "Desktop"
resolution: ""
fullscreen: true
auto_restart: true
restart_delay: 3
```

## First-time Sunshine pairing

1. Set `mode: pair` in the Moonlight app configuration and restart the app.
2. On the Sunshine PC, open `https://localhost:47990`, choose **PIN**, and enter
   the code displayed on the Pi's HDMI screen. Wait for the pairing confirmation.
3. Set `mode: stream` and start or restart the app.

Moonlight stores the client identity in the app's persistent `/data/moonlight-config`
folder, so normal restarts and updates keep the pairing.

## Notes

- The addon requires `/dev/dri/*` and `/dev/renderD128` access (declared in `config.yaml`).
- Recommended: run the PC with [Sunshine](https://github.com/Sunshine-Streaming/Sunshine)
  (HEVC for 1080p/60 on the Pi 5).
