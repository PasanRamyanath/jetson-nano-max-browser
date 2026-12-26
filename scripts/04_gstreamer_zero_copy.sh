#!/usr/bin/env bash
set -euo pipefail

echo "=== [04] Zero-Copy GStreamer NVDEC Wrapper (nvv4l2decoder ! nv3dsink) ==="

# Clear potentially stale GStreamer plugin cache
rm -rf "$HOME/.cache/gstreamer-1.0"

if ! gst-inspect-1.0 nvv4l2decoder >/dev/null 2>&1; then
  echo "[!] WARNING: nvv4l2decoder not found. Ensure 'nvidia-l4t-gstreamer' is installed."
else
  echo "[*] Verified nvv4l2decoder plugin is available."
fi

sudo tee /usr/local/bin/jetson-gst-play >/dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

# Ultra-low-CPU zero-copy NVDEC playback for progressive H.264 / direct streams
# Usage: jetson-gst-play <URL> [max_height]
URL="${1:-}"
MAX_H="${2:-1080}"
YTDLP="$HOME/.venvs/ytdlp/bin/yt-dlp"

if [[ -z "$URL" ]]; then
  echo "Usage: jetson-gst-play <URL> [max_height]" >&2
  exit 1
fi

STREAM_URL="$("$YTDLP" \
  --js-runtimes quickjs:/usr/local/bin/qjs \
  -f "best[ext=mp4][vcodec^=avc1][height<=${MAX_H}]/best[ext=mp4][protocol=https]/best[protocol=https]" \
  -g "$URL" | head -n 1)"

if [[ -z "$STREAM_URL" ]]; then
  echo "No progressive stream found; falling back to mpv..." >&2
  exec /usr/local/bin/mpv "$URL"
fi

# Keep decoded frames inside video/x-raw(memory:NVMM) end-to-end
exec gst-launch-1.0 \
  souphttpsrc location="$STREAM_URL" is-live=false ! \
  qtdemux name=demux \
  demux.video_0 ! queue max-size-buffers=0 max-size-time=0 ! h264parse ! \
    nvv4l2decoder enable-max-performance=1 ! nv3dsink sync=true \
  demux.audio_0 ! queue ! aacparse ! avdec_aac ! audioconvert ! autoaudiosink
EOF

sudo chmod +x /usr/local/bin/jetson-gst-play
echo "=== [04] Done (/usr/local/bin/jetson-gst-play installed) ==="
