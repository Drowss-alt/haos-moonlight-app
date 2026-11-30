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

## Installing on the Pi (HAOS)

1. Push the repo to GitHub (replace `YOUR_USERNAME` in `config.yaml` and `repository.json`).
2. On the Pi, go to **Settings → Add-ons → Add-ons (repository)** and add the repo URL:
   `https://github.com/<your-username>/haos-moonlight`
3. Install the "Moonlight" addon and set the config:

```yaml
host: "192.168.1.50"   # your Sunshine PC
app: "Desktop"
resolution: ""
fullscreen: true
auto_restart: true
restart_delay: 3
scale: ""
```

## Notes

- The addon requires `/dev/dri/*` and `/dev/renderD128` access (declared in `config.yaml`).
- If the Sunshine PC is on a different network, set `host_network: true` and restart the addon.
- Recommended: run the PC with [Sunshine](https://github.com/Sunshine-Streaming/Sunshine)
  (HEVC for 1080p/60 on the Pi 5).
