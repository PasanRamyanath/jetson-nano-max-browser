#!/usr/bin/env bash
set -euo pipefail

WITH_LXDE=false
if [[ "${1:-}" == "--with-lxde" ]]; then
  WITH_LXDE=true
fi

echo "=== [01] Jetson Nano System, Power, Clocks & RAM Tuning ==="

# 1. Set 10W MAXN power mode (requires 5V/4A barrel jack + J48 jumper for sustained load)
if command -v nvpmodel >/dev/null 2>&1; then
  echo "[*] Setting 10W MAXN power mode (nvpmodel -m 0)..."
  sudo nvpmodel -m 0
fi

# 2. Install persistent systemd service for jetson_clocks --fan
if command -v jetson_clocks >/dev/null 2>&1; then
  echo "[*] Creating jetson-clocks-max.service..."
  sudo tee /etc/systemd/system/jetson-clocks-max.service >/dev/null << 'EOF'
[Unit]
Description=Maximize Jetson Nano Clocks and PWM Fan
After=multi-user.target nvpmodel.service

[Service]
Type=oneshot
ExecStartPre=/bin/sleep 10
ExecStart=/usr/bin/jetson_clocks --fan
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
  sudo systemctl daemon-reload
  sudo systemctl enable jetson-clocks-max.service
  sudo /usr/bin/jetson_clocks --fan || true
fi

# 3. Layer a 4 GB disk swapfile alongside JetPack's default 2 GB zram
SWAPFILE="/mnt/4GB.swap"
if [[ ! -f "$SWAPFILE" ]]; then
  echo "[*] Creating 4 GB swapfile at $SWAPFILE (keeps 2 GB zram intact)..."
  sudo fallocate -l 4G "$SWAPFILE"
  sudo chmod 600 "$SWAPFILE"
  sudo mkswap "$SWAPFILE"
  sudo swapon "$SWAPFILE"
else
  echo "[*] Swapfile $SWAPFILE already exists."
  sudo swapon "$SWAPFILE" 2>/dev/null || true
fi

if ! grep -q "^${SWAPFILE} " /etc/fstab; then
  sudo sh -c "echo '${SWAPFILE} swap swap defaults 0 0' >> /etc/fstab"
fi

# 4. Disable WiFi power-save to prevent streaming micro-stutters
WIFI_CONF="/etc/NetworkManager/conf.d/default-wifi-powersave-on.conf"
if [[ -f "$WIFI_CONF" ]]; then
  echo "[*] Disabling NetworkManager WiFi power save..."
  sudo sed -i 's/wifi\.powersave = 3/wifi.powersave = 2/' "$WIFI_CONF" || true
fi

# 5. Optional LXDE + lightdm switch (~1 GB RAM savings vs GNOME3/gdm3)
if [[ "$WITH_LXDE" == "true" ]]; then
  echo "[*] Installing LXDE + lightdm + compton..."
  echo "    NOTE: If using headless SSH over WiFi, ensure your WiFi profile is marked 'All users may connect' before rebooting."
  sudo apt-get update
  sudo apt-get install -y lxde compton lightdm
  echo "[*] Run 'sudo dpkg-reconfigure lightdm' to select lightdm, then reboot."
else
  echo "[*] Skipping LXDE install (run with --with-lxde to save ~1 GB RAM vs GNOME3/GDM3)."
fi

echo "=== [01] Done ==="
