"""Simulator ESP32-CAM: handshake lalu kirim frame JPEG lewat WebSocket.

Contoh:
  python tools/simulate_camera.py --server http://localhost:8000 --token <TOKEN> --seconds 30
"""
import argparse
import io
import json
import time
import urllib.request

from PIL import Image, ImageDraw
from websockets.sync.client import connect


def make_frame(n: int) -> bytes:
    img = Image.new("RGB", (320, 240), (20, 40, 80))
    d = ImageDraw.Draw(img)
    x = (n * 6) % 280
    d.rectangle([x, 100, x + 40, 140], fill=(255, 180, 0))
    d.text((10, 10), f"frame {n}  {time.strftime('%H:%M:%S')}", fill=(255, 255, 255))
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=70)
    return buf.getvalue()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--server", default="http://localhost:8000")
    p.add_argument("--token", required=True)
    p.add_argument("--fps", type=float, default=5)
    p.add_argument("--seconds", type=float, default=30)
    a = p.parse_args()

    # 1) handshake: pastikan token sah (setara "pull dulu ke NAS" di catatan dosen)
    req = urllib.request.Request(
        a.server.rstrip("/") + "/api/device/handshake",
        method="POST", headers={"X-Device-Token": a.token},
    )
    with urllib.request.urlopen(req, timeout=10) as r:
        info = json.load(r)
    print("handshake OK:", info)

    # 2) buka WebSocket dan kirim frame
    ws_url = a.server.rstrip("/").replace("http", "ws", 1) + info["ws_path"]
    with connect(ws_url, additional_headers={"X-Device-Token": a.token}) as ws:
        start = time.monotonic()
        n = 0
        while time.monotonic() - start < a.seconds:
            ws.send(make_frame(n))
            n += 1
            wait = start + n / a.fps - time.monotonic()
            if wait > 0:
                time.sleep(wait)
        print(f"selesai: {n} frame dikirim dalam {time.monotonic() - start:.1f} detik")


if __name__ == "__main__":
    main()
