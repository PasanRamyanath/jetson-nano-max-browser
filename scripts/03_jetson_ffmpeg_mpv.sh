#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$HOME/.cache/jetson-nano-max-browser-build"
mkdir -p "$BUILD_DIR"

echo "=== [03] Building jetson-ffmpeg (libnvmpi) + FFmpeg 4.2 + mpv (EGL/nvmpi-copy) ==="

echo "[*] Installing FFmpeg & mpv build dependencies..."
sudo apt-get update
sudo apt-get install -y \
  git curl cmake build-essential pkg-config yasm nasm autoconf automake libtool \
  libssl-dev libv4l-dev libass-dev libfreetype6-dev libfribidi-dev libfontconfig1-dev \
  libegl1-mesa-dev libgles2-mesa-dev libgl1-mesa-dev \
  libx11-dev libxext-dev libxrandr-dev libxinerama-dev libxss-dev libxv-dev \
  libasound2-dev libpulse-dev libluajit-5.1-dev libuchardet-dev \
  libjpeg-dev liblcms2-dev libarchive-dev libbluray-dev libdvdread-dev \
  python3-minimal

# Ensure NVIDIA Jetson Multimedia API headers exist (required by jetson-ffmpeg)
if [[ ! -d /usr/src/jetson_multimedia_api ]]; then
  echo "[*] Installing nvidia-l4t-jetson-multimedia-api..."
  sudo apt-get install -y nvidia-l4t-jetson-multimedia-api
fi

# 1. Build and install jocover/jetson-ffmpeg (libnvmpi)
echo "[*] Building jetson-ffmpeg (libnvmpi)..."
cd "$BUILD_DIR"
if [[ ! -d jetson-ffmpeg ]]; then
  git clone --depth 1 https://github.com/jocover/jetson-ffmpeg.git
fi
cd jetson-ffmpeg
mkdir -p build && cd build
cmake ..
make -j"$(nproc)"
sudo make install
sudo ldconfig

# 2. Build FFmpeg release/4.2 patched with nvmpi into /usr/local
if ! /usr/local/bin/ffmpeg -decoders 2>/dev/null | grep -q h264_nvmpi; then
  echo "[*] Building FFmpeg release/4.2 with --enable-nvmpi..."
  cd "$BUILD_DIR"
  rm -rf ffmpeg
  git clone --depth 1 -b release/4.2 https://git.ffmpeg.org/ffmpeg.git ffmpeg
  cd ffmpeg
  git apply "$BUILD_DIR/jetson-ffmpeg/ffmpeg_nvmpi.patch"
  ./configure \
    --prefix=/usr/local \
    --enable-shared \
    --enable-pic \
    --enable-nvmpi \
    --enable-gpl \
    --enable-nonfree \
    --enable-openssl \
    --extra-libs="-lv4l2 -L/usr/lib/aarch64-linux-gnu/tegra -lnvbuf_utils"
  make -j"$(nproc)"
  sudo make install
  sudo ldconfig
else
  echo "[*] /usr/local/bin/ffmpeg with h264_nvmpi already installed."
fi

# 3. Build mpv v0.34.1 linked against /usr/local nvmpi-enabled libavcodec
if [[ ! -x /usr/local/bin/mpv ]]; then
  echo "[*] Building mpv v0.34.1 against /usr/local FFmpeg (nvmpi)..."
  cd "$BUILD_DIR"
  rm -rf mpv
  git clone --depth 1 -b v0.34.1 https://github.com/mpv-player/mpv.git
  cd mpv
  ./bootstrap.py
  PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:${PKG_CONFIG_PATH:-}" \
    LDFLAGS="-Wl,-rpath,/usr/local/lib -L/usr/local/lib" \
    ./waf configure \
      --prefix=/usr/local \
      --enable-egl-x11 \
      --enable-gl-x11 \
      --enable-lua \
      --enable-libass \
      --enable-alsa \
      --enable-pulse
  ./waf build -j"$(nproc)"
  sudo ./waf install
  sudo ldconfig
else
  echo "[*] /usr/local/bin/mpv already installed."
fi

# 4. Install mpv configs (substituting $HOME)
mkdir -p "$HOME/.config/mpv/scripts" "$HOME/.config/mpv/script-opts"
sed "s|__HOME__|$HOME|g" "$ROOT_DIR/config/mpv.conf" > "$HOME/.config/mpv/mpv.conf"
cp "$ROOT_DIR/config/input.conf" "$HOME/.config/mpv/input.conf"

# 5. Install mpv-quality-menu v4.1.2 (last release compatible with mpv v0.34.1; v4.2.0+ requires mpv >= 0.39.0)
echo "[*] Installing mpv-quality-menu v4.1.2 (mpv 0.34.1 compatible)..."
curl -fsSL "https://github.com/christoph-heinrich/mpv-quality-menu/releases/download/v4.1.2/quality-menu.lua" \
  -o "$HOME/.config/mpv/scripts/quality-menu.lua"

cat > "$HOME/.config/mpv/script-opts/quality-menu.conf" << EOF
# Press F in mpv to switch YouTube video resolution, Alt+f for audio
up_binding=UP WHEEL_UP
down_binding=DOWN WHEEL_DOWN
select_binding=ENTER MBTN_LEFT
close_menu_binding=ESC MBTN_RIGHT F
fetch_formats=yes
ytdl_ver=yt-dlp
EOF

# Symlink yt-dlp into /usr/local/bin so quality-menu.lua v4.1.2 finds our Python 3.11 yt-dlp on PATH
if [[ -x "$HOME/.venvs/ytdlp/bin/yt-dlp" ]]; then
  sudo ln -sf "$HOME/.venvs/ytdlp/bin/yt-dlp" /usr/local/bin/yt-dlp
fi

echo "=== [03] Done (mpv configured with hwdec=nvmpi-copy, PBO anti-stutter & quality-menu v4.1.2) ==="
