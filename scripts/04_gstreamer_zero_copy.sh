#!/usr/bin/env bash
set -euo pipefail

echo "=== [04] Zero-Copy GStreamer NVDEC Wrapper (Dual-Stream DASH + Progressive) ==="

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

# Ultra-low-CPU zero-copy NVDEC playback for YouTube DASH (1080p60 / 4K SDR) & direct streams
# Usage: jetson-gst-play <URL> [max_height]
URL="${1:-}"
MAX_H="${2:-1080}"
YTDLP="$HOME/.venvs/ytdlp/bin/yt-dlp"

if [[ -z "$URL" ]]; then
  echo "Usage: jetson-gst-play <URL> [max_height]" >&2
  exit 1
fi

# Prefer H.264 DASH (avc1 + mp4a) for cleanest GStreamer qtdemux/h264parse zero-copy,
# falling back to VP9 Profile 0 (8-bit: vp09.00 / vp9) or muxed MP4.
mapfile -t LINES < <("$YTDLP" \
  --js-runtimes quickjs:/usr/local/bin/qjs \
  -f "bestvideo[vcodec^=avc1][height<=${MAX_H}]+bestaudio[acodec^=mp4a]/bestvideo[vcodec^=vp09.00][height<=${MAX_H}]+bestaudio/bestvideo[vcodec^=vp9][vcodec!^=vp09.02][height<=${MAX_H}]+bestaudio/best[ext=mp4][vcodec^=avc1][height<=${MAX_H}]" \
  --print "%(vcodec)s" \
  --print "%(urls)s" \
  "$URL" 2>/dev/null || true)

if [[ "${#LINES[@]}" -lt 2 ]]; then
  echo "Could not resolve GStreamer stream; falling back to mpv..." >&2
  exec /usr/local/bin/mpv "$URL"
fi

VCODEC="${LINES[0]}"
VIDEO_URL="${LINES[1]}"
AUDIO_URL="${LINES[2]:-}"

# Dual-stream DASH (1080p60 / 4K SDR)
if [[ -n "$AUDIO_URL" ]]; then
  if [[ "$VCODEC" == avc1* || "$VCODEC" == h264* ]]; then
    exec gst-launch-1.0 \
      souphttpsrc location="$VIDEO_URL" is-live=false ! qtdemux ! queue max-size-buffers=0 max-size-time=0 ! \
        h264parse ! nvv4l2decoder enable-max-performance=1 ! nv3dsink sync=true \
      souphttpsrc location="$AUDIO_URL" is-live=false ! decodebin ! queue ! audioconvert ! audioresample ! autoaudiosink
  elif [[ "$VCODEC" == vp9* || "$VCODEC" == vp09* ]]; then
    exec gst-launch-1.0 \
      souphttpsrc location="$VIDEO_URL" is-live=false ! matroskademux ! queue max-size-buffers=0 max-size-time=0 ! \
        nvv4l2decoder enable-max-performance=1 ! nv3dsink sync=true \
      souphttpsrc location="$AUDIO_URL" is-live=false ! decodebin ! queue ! audioconvert ! audioresample ! autoaudiosink
  fi
fi

# Single muxed progressive MP4 fallback (H.264 only; otherwise hand off to mpv)
if [[ "$VCODEC" == avc1* || "$VCODEC" == h264* ]]; then
  exec gst-launch-1.0 \
    souphttpsrc location="$VIDEO_URL" is-live=false ! \
    qtdemux name=demux \
    demux.video_0 ! queue max-size-buffers=0 max-size-time=0 ! h264parse ! \
      nvv4l2decoder enable-max-performance=1 ! nv3dsink sync=true \
    demux.audio_0 ! queue ! aacparse ! avdec_aac ! audioconvert ! autoaudiosink
fi

echo "Unsupported codec ($VCODEC) for GStreamer pipeline; falling back to mpv..." >&2
exec /usr/local/bin/mpv "$URL"
EOF

sudo chmod +x /usr/local/bin/jetson-gst-play
echo "=== [04] Done (/usr/local/bin/jetson-gst-play with dual-stream DASH zero-copy installed) ==="
