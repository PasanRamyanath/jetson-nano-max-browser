#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat << 'EOF'
Usage: ./install.sh [OPTIONS]

Options:
  --all                 Run steps 01 through 05 in order
  --with-lxde           Also install LXDE + lightdm in step 01 (saves ~1 GB RAM)
  --extension-id <ID>   Register Chromium extension ID for native messaging
  --verify              Verify NVDEC, Python 3.11, yt-dlp, quickjs, mpv, GStreamer, and native host
  -h, --help            Show this help message
EOF
}

RUN_ALL=false
WITH_LXDE=""
EXT_ID=""
VERIFY_ONLY=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) RUN_ALL=true; shift ;;
    --with-lxde) WITH_LXDE="--with-lxde"; shift ;;
    --extension-id) EXT_ID="$2"; shift 2 ;;
    --verify) VERIFY_ONLY=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

verify_stack() {
  echo "=== Jetson Nano Max Browser Verification ==="
  echo -n "[Power Mode] "; sudo nvpmodel -q 2>/dev/null | head -n 2 || echo "nvpmodel not available"
  echo -n "[System Python] "; /usr/bin/python3 --version || true
  echo -n "[Python 3.11] "; /usr/local/bin/python3.11 --version 2>/dev/null || echo "NOT INSTALLED"
  echo -n "[yt-dlp] "; "$HOME/.venvs/ytdlp/bin/yt-dlp" --version 2>/dev/null || echo "NOT INSTALLED"
  echo -n "[QuickJS] "; command -v qjs >/dev/null && echo "OK ($(command -v qjs))" || echo "NOT INSTALLED"
  echo -n "[FFmpeg nvmpi] "; /usr/local/bin/ffmpeg -decoders 2>/dev/null | grep -E "h264_nvmpi|vp9_nvmpi" | tr '\n' ' ' || echo "NOT FOUND"
  echo ""
  echo -n "[mpv] "; /usr/local/bin/mpv --version 2>/dev/null | head -n 1 || echo "NOT INSTALLED"
  echo -n "[GStreamer nvv4l2decoder] "; gst-inspect-1.0 nvv4l2decoder >/dev/null 2>&1 && echo "OK" || echo "NOT FOUND (try rm -rf ~/.cache/gstreamer-1.0)"
  echo -n "[Native Host] "; [[ -x /usr/local/bin/jetson-nvdec-host ]] && echo "OK (/usr/local/bin/jetson-nvdec-host)" || echo "NOT INSTALLED"
  echo -n "[Chromium Wrapper] "; [[ -x /usr/local/bin/chromium-jetson ]] && echo "OK (/usr/local/bin/chromium-jetson)" || echo "NOT INSTALLED"
  echo -n "[Swap / zram] "; swapon --show || true
  echo "============================================"
}

if [[ "$VERIFY_ONLY" == "true" ]]; then
  verify_stack
  exit 0
fi

if [[ "$RUN_ALL" == "false" ]]; then
  usage
  exit 0
fi

"$ROOT_DIR/scripts/01_system_tune.sh" ${WITH_LXDE:+$WITH_LXDE}
"$ROOT_DIR/scripts/02_python311_ytdlp_quickjs.sh"
"$ROOT_DIR/scripts/03_jetson_ffmpeg_mpv.sh"
"$ROOT_DIR/scripts/04_gstreamer_zero_copy.sh"
if [[ -n "$EXT_ID" ]]; then
  "$ROOT_DIR/scripts/05_browser_integration.sh" --extension-id "$EXT_ID"
else
  "$ROOT_DIR/scripts/05_browser_integration.sh"
fi

verify_stack
echo ""
echo "Next step: Launch 'chromium-jetson', load '$ROOT_DIR/extension' in chrome://extensions (Developer mode),"
echo "then run: ./scripts/05_browser_integration.sh --extension-id <YOUR_EXTENSION_ID>"
