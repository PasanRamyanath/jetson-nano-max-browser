#!/usr/bin/env python3
"""Native Messaging Host for Jetson Nano NVDEC Browser Handoff (com.jetson.nvdec)."""

import json
import logging
import os
import socket
import struct
import subprocess
import sys
from pathlib import Path

LOG_DIR = Path.home() / ".cache" / "jetson-nvdec"
LOG_DIR.mkdir(parents=True, exist_ok=True)
logging.basicConfig(
    filename=str(LOG_DIR / "host.log"),
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
)

MPV_BIN = "/usr/local/bin/mpv"
GST_BIN = "/usr/local/bin/jetson-gst-play"
IPC_SOCKET = "/tmp/mpvsocket"
ALLOWED_SCHEMES = ("http://", "https://", "file://")


def read_message():
    raw_len = sys.stdin.buffer.read(4)
    if len(raw_len) < 4:
        return None
    msg_len = struct.unpack("<I", raw_len)[0]
    raw_msg = sys.stdin.buffer.read(msg_len)
    return json.loads(raw_msg.decode("utf-8"))


def send_message(payload):
    encoded = json.dumps(payload).encode("utf-8")
    sys.stdout.buffer.write(struct.pack("<I", len(encoded)))
    sys.stdout.buffer.write(encoded)
    sys.stdout.buffer.flush()


def queue_in_running_mpv(url):
    if not os.path.exists(IPC_SOCKET):
        return False
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(1.5)
        sock.connect(IPC_SOCKET)
        cmd = json.dumps({"command": ["loadfile", url, "append-play"]}) + "\n"
        sock.sendall(cmd.encode("utf-8"))
        sock.close()
        return True
    except OSError as exc:
        logging.warning("IPC queue failed (%s); spawning fresh mpv", exc)
        return False


def launch_detached(cmd):
    env = os.environ.copy()
    env.setdefault("DISPLAY", ":0")
    subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        env=env,
        start_new_session=True,
    )


def handle_request(req):
    action = req.get("action", "play")
    url = req.get("url", "").strip()
    start_time = req.get("startTime", 0)
    use_cookies = bool(req.get("useCookies", False))

    if not url or not url.lower().startswith(ALLOWED_SCHEMES):
        return {"ok": False, "error": "Invalid or missing URL"}

    logging.info("Action=%s start=%s cookies=%s url=%s", action, start_time, use_cookies, url)

    if action == "gstreamer":
        launch_detached([GST_BIN, url, "1080"])
        return {"ok": True, "mode": "gstreamer"}

    if action == "queue" and queue_in_running_mpv(url):
        return {"ok": True, "mode": "mpv-queued"}

    cmd = [MPV_BIN, "--force-window=immediate"]
    if action == "play_4k":
        cmd.append("--profile=4k-sdr")
    if isinstance(start_time, (int, float)) and start_time >= 2:
        # Override mpv's save-position-on-quit with the exact browser timestamp
        cmd.append("--no-resume-playback")
        cmd.append(f"--start={int(start_time)}")
    if use_cookies:
        cmd.append("--ytdl-raw-options-append=cookies-from-browser=chromium")
    cmd.append(url)

    launch_detached(cmd)
    return {"ok": True, "mode": action}


def main():
    try:
        req = read_message()
        if req is None:
            return
        resp = handle_request(req)
        send_message(resp)
    except Exception as exc:
        logging.exception("Host error")
        send_message({"ok": False, "error": str(exc)})


if __name__ == "__main__":
    main()
