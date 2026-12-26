#!/usr/bin/env bash
set -euo pipefail

echo "=== [02] Isolated Python 3.11 + yt-dlp + QuickJS (Preserving System Python 3.6.9) ==="

PY_VER="3.11.11"
BUILD_DIR="$HOME/.cache/jetson-nano-max-browser-build"
VENV_DIR="$HOME/.venvs/ytdlp"
mkdir -p "$BUILD_DIR"

echo "[*] Installing build dependencies..."
sudo apt-get update
sudo apt-get install -y \
  build-essential curl wget git pkg-config ca-certificates \
  libssl-dev zlib1g-dev libbz2-dev libreadline-dev libsqlite3-dev \
  libncurses5-dev libncursesw5-dev xz-utils tk-dev libffi-dev liblzma-dev uuid-dev

# 1. Build Python 3.11 via make altinstall (never touches /usr/bin/python3 -> 3.6.9)
if [[ ! -x /usr/local/bin/python3.11 ]]; then
  echo "[*] Building Python ${PY_VER} into /usr/local/bin/python3.11..."
  cd "$BUILD_DIR"
  if [[ ! -f "Python-${PY_VER}.tgz" ]]; then
    curl -fsSLO "https://www.python.org/ftp/python/${PY_VER}/Python-${PY_VER}.tgz"
  fi
  rm -rf "Python-${PY_VER}"
  tar -xzf "Python-${PY_VER}.tgz"
  cd "Python-${PY_VER}"
  ./configure --enable-optimizations --with-ensurepip=install
  make -j"$(nproc)"
  sudo make altinstall
else
  echo "[*] /usr/local/bin/python3.11 already installed: $(/usr/local/bin/python3.11 --version)"
fi

# 2. Create isolated venv and install yt-dlp[default] (includes yt-dlp-ejs)
if [[ ! -d "$VENV_DIR" ]]; then
  echo "[*] Creating venv at $VENV_DIR..."
  /usr/local/bin/python3.11 -m venv "$VENV_DIR"
fi
echo "[*] Installing/updating yt-dlp[default]..."
"$VENV_DIR/bin/pip" install --upgrade pip setuptools wheel
"$VENV_DIR/bin/pip" install --upgrade "yt-dlp[default]"

# 3. Build QuickJS from source for YouTube n-challenge JS runtime (glibc 2.27 safe)
if ! command -v qjs >/dev/null 2>&1; then
  echo "[*] Building QuickJS from source into /usr/local/bin/qjs..."
  cd "$BUILD_DIR"
  rm -rf quickjs
  git clone --depth 1 https://github.com/bellard/quickjs.git
  cd quickjs
  make -j"$(nproc)" qjs
  sudo install -m 0755 qjs /usr/local/bin/qjs
else
  echo "[*] QuickJS already installed at $(command -v qjs)"
fi

# 4. Write Tegra210-safe yt-dlp config
mkdir -p "$HOME/.config/yt-dlp"
cat > "$HOME/.config/yt-dlp/config" << 'EOF'
# Tegra210 / Jetson Nano yt-dlp defaults
--js-runtimes quickjs:/usr/local/bin/qjs
# Exclude AV1 (no Tegra210 HW decode) and 10-bit VP9 Profile 2 (HDR)
-f bestvideo[vcodec!^=av01][vcodec!^=vp09.02][height<=1080]+bestaudio/best[vcodec!^=av01][height<=1080]/best[vcodec!^=av01]
--write-subs
--write-auto-subs
--sub-langs en.*,en
EOF

echo "=== [02] Done (System Python remains: $(/usr/bin/python3 --version)) ==="
