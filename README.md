# Jetson Nano Max Browser (JetPack 4.6.6 / L4T R32.7.6)

Maximize browser responsiveness and **NVDEC hardware video decoding** on **Jetson Nano 4GB** (`JetPack 4.6.6`, `L4T R32.7.6`, `Ubuntu 18.04 arm64`, system `Python 3.6.9`) without losing any YouTube or web video features.

## Architecture (Path A — Hybrid GPU Browser + Native NVDEC)

Stock Chromium 112 on JetPack 4.6.6 accelerates **UI, page compositing, 2D canvas, and WebGL** on the 128-core Maxwell GPU, but decodes all video in software on the ARM Cortex-A57 CPU. This stack bridges the gap:

1. **System & GPU Optimization:** Locks 10W MAXN clocks (`nvpmodel -m 0`, `jetson_clocks --fan`), adds a 4 GB disk swapfile alongside 2 GB `zram`, disables WiFi power-save lag, and launches Chromium with Tegra-safe X11/EGL GPU flags (`--use-gl=egl --enable-gpu-rasterization --ignore-gpu-blocklist`).
2. **Isolated Modern `yt-dlp` Runtime (Zero Risk to Python 3.6.9):** Compiles **Python 3.11** via `make altinstall` (`/usr/local/bin/python3.11`) + isolated venv (`~/.venvs/ytdlp`) + **`quickjs`** from source (`/usr/local/bin/qjs`) for YouTube's `n`-challenge—leaving Ubuntu 18.04's system Python 3.6.9 completely untouched.
3. **Full-Featured NVDEC Playback (`mpv` + `jetson-ffmpeg`):** Compiles `libnvmpi` (`jetson-ffmpeg`), FFmpeg 4.2 (`--enable-nvmpi`), and `mpv` with `hwdec=nvmpi-copy` and `vo=gpu` (`gpu-context=x11egl`). Also includes a zero-copy GStreamer launcher (`nvv4l2decoder ! nv3dsink`) for ultra-low-CPU playback.
4. **One-Click Chromium Extension + Native Messaging Host:** Click the toolbar button, right-click any video/link, or press **`Alt+Shift+V`** to hand off YouTube or any HTML5 video to Jetson NVDEC—automatically pausing the browser `<video>` and resuming at the exact second.

## Preserved YouTube & Web Video Features

| Feature | How It Works |
| :--- | :--- |
| **Comments, Likes, Subscribe, Search, Live Chat, Recommendations** | Stay live inside Chromium right next to (or behind) the `mpv` window |
| **Exact Timestamp Resume** | Extension reads `<video>.currentTime`, pauses the browser video, and starts `mpv` at `--start=<sec>` |
| **On-the-Fly Quality Switching (360p–1080p60 / 1440p / 4K SDR)** | Press **`F`** in `mpv` (`mpv-quality-menu`), filtered to Tegra210 NVDEC codecs (blocks AV1 & 10-bit HDR) |
| **Subtitles & Auto-Generated Captions** | Loaded automatically via `yt-dlp`; press **`c`** or **`v`** to toggle captions, **`J`** (`Shift+J`) to cycle languages |
| **YouTube Chapters** | Loaded automatically on the `mpv` seekbar; press **`PgUp`** / **`PgDn`** to jump chapters |
| **Playlists & Queueing** | Full playlists play natively (`<` / `>`, **`F8`** for list); right-click → **Queue in Jetson NVDEC** appends via `/tmp/mpvsocket` |
| **Playback Speed (0.25×–4×)** | Press **`[`** / **`]`** (pitch-corrected), **`Backspace`** to reset to `1.0×` |
| **Logged-In / Age-Restricted / Private Videos** | Toggle Chromium cookie passthrough in the extension right-click menu (`--cookies-from-browser=chromium`) |
| **Other Websites (Twitch, Vimeo, Reddit, HTML5 `<video>`)** | Supports 1,000+ `yt-dlp` sites plus direct `<video src>` extraction fallback |
| **In-Browser Short Clips / Previews** | Still play normally in Chromium; built-in `codec_guard.js` automatically blocks AV1 & 10-bit HDR so Chromium serves lighter H.264/VP9 inline |

## Quick Start (On Your Jetson Nano)

```bash
git clone https://github.com/PasanRamyanath/jetson-nano-max-browser.git
cd jetson-nano-max-browser
chmod +x install.sh scripts/*.sh
./install.sh --all
```

> **Optional (~1 GB RAM savings):** To switch from GNOME3/GDM3 (~1.5 GB idle) to LXDE + `lightdm` (~400 MB idle), run `./scripts/01_system_tune.sh --with-lxde` after reading the headless-login note inside the script.

### Load the Chromium Extension
1. Launch Chromium via **`chromium-jetson`** (or the **Chromium (Jetson GPU)** app menu entry).
2. Open `chrome://extensions`, enable **Developer mode**, click **Load unpacked**, and select the `extension/` folder in this repo.
3. Copy the generated **Extension ID** and register it with the native host:
   ```bash
   ./scripts/05_browser_integration.sh --extension-id <YOUR_EXTENSION_ID>
   ```

## Verify Real NVDEC & GPU Offload

Run in a terminal while playing a 1080p60 or 4K SDR YouTube video:

```bash
./install.sh --verify
sudo tegrastats --interval 1000
```

- **`NVDEC` appears in `tegrastats` (e.g. `NVDEC 716`)** → Hardware video decoding is active (NVIDIA omits `NVDEC` when idle).
- **`GR3D_FREQ`** ramps up → 128-core Maxwell GPU is accelerating rendering/compositing.
- **`EMC_FREQ` at `1600`** → Memory bus is running at full speed.
- Press **`i`** inside `mpv` to inspect active `hwdec: nvmpi-copy`, codec, dropped frames, and bitrate.
