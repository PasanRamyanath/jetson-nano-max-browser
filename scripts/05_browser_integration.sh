#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXT_ID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --extension-id) EXT_ID="$2"; shift 2 ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
done

echo "=== [05] Installing Tuned Chromium Launcher & Native Messaging Host ==="

# 1. Install tuned Chromium launcher (X11/EGL Maxwell GPU acceleration)
sudo tee /usr/local/bin/chromium-jetson >/dev/null << 'EOF'
#!/usr/bin/env bash
exec chromium-browser \
  --use-gl=egl \
  --enable-gpu-rasterization \
  --ignore-gpu-blocklist \
  --enable-gpu-memory-buffer-compositor-resources \
  "$@"
EOF
sudo chmod +x /usr/local/bin/chromium-jetson

# 2. Install Desktop entry
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/chromium-jetson.desktop" << 'EOF'
[Desktop Entry]
Version=1.0
Name=Chromium (Jetson GPU)
Comment=Chromium tuned for Jetson Nano Maxwell EGL GPU + NVDEC handoff
Exec=/usr/local/bin/chromium-jetson %U
Icon=chromium-browser
Terminal=false
Type=Application
Categories=Network;WebBrowser;
EOF

# 3. Install Native Messaging Host using isolated Python 3.11 venv
PY311_BIN="$HOME/.venvs/ytdlp/bin/python"
if [[ ! -x "$PY311_BIN" ]]; then
  PY311_BIN="/usr/bin/python3"
fi

{
  echo "#!${PY311_BIN}"
  tail -n +2 "$ROOT_DIR/host/jetson-nvdec-host.py"
} | sudo tee /usr/local/bin/jetson-nvdec-host >/dev/null
sudo chmod +x /usr/local/bin/jetson-nvdec-host

# 4. Register Native Messaging Manifest for Chromium
if [[ -z "$EXT_ID" ]]; then
  echo "[!] No --extension-id passed yet. Writing placeholder manifest."
  echo "    After loading '$ROOT_DIR/extension' in chrome://extensions, re-run:"
  echo "    ./scripts/05_browser_integration.sh --extension-id <YOUR_EXTENSION_ID>"
  ALLOWED_ORIGINS='["chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/"]'
else
  ALLOWED_ORIGINS="[\"chrome-extension://${EXT_ID}/\"]"
fi

MANIFEST_JSON=$(cat << EOF
{
  "name": "com.jetson.nvdec",
  "description": "Jetson Nano NVDEC hardware video playback host (mpv + GStreamer)",
  "path": "/usr/local/bin/jetson-nvdec-host",
  "type": "stdio",
  "allowed_origins": ${ALLOWED_ORIGINS}
}
EOF
)

sudo mkdir -p /etc/chromium-browser/native-messaging-hosts /etc/chromium/native-messaging-hosts
echo "$MANIFEST_JSON" | sudo tee /etc/chromium-browser/native-messaging-hosts/com.jetson.nvdec.json >/dev/null
echo "$MANIFEST_JSON" | sudo tee /etc/chromium/native-messaging-hosts/com.jetson.nvdec.json >/dev/null

mkdir -p "$HOME/.config/chromium/NativeMessagingHosts"
echo "$MANIFEST_JSON" > "$HOME/.config/chromium/NativeMessagingHosts/com.jetson.nvdec.json"

echo "=== [05] Done ==="
