"""Perekam: frame JPEG dari kamera dimasukkan ke ffmpeg, hasilnya potongan video MP4.

Memakai subprocess biasa (bukan asyncio subprocess) supaya jalan juga di Windows.
Mendukung penyimpanan lokal maupun Network Share (UNC path / Mapped Drive).
"""
import asyncio
import json
import logging
import os
import shutil
import subprocess
import time
from pathlib import Path

from .config import FFMPEG_BIN, FPS, SEGMENT_SECONDS

log = logging.getLogger("camcloud.recorder")

# id kamera yang sedang mengirim (dipakai untuk status online)
active_cameras: set[int] = set()


class StreamHub:
    """Broker in-memory non-blocking untuk WebSocket Frame Relay ke klien penonton."""

    def __init__(self, max_queue: int = 2):
        self._subscribers: dict[int, set[asyncio.Queue]] = {}
        self._latest_frames: dict[int, bytes] = {}
        self._max_queue = max_queue

    def subscribe(self, cam_id: int) -> asyncio.Queue:
        q: asyncio.Queue = asyncio.Queue(maxsize=self._max_queue)
        self._subscribers.setdefault(cam_id, set()).add(q)
        return q

    def unsubscribe(self, cam_id: int, q: asyncio.Queue):
        subs = self._subscribers.get(cam_id)
        if not subs:
            return
        subs.discard(q)
        if not subs:
            self._subscribers.pop(cam_id, None)

    def _push(self, q: asyncio.Queue, item: tuple[str, bytes | str]):
        # Jika antrean penuh, buang pesan terlama agar latensi live tetap rendah dan ingest tidak terblokir
        if q.full():
            try:
                q.get_nowait()
            except asyncio.QueueEmpty:
                pass
        try:
            q.put_nowait(item)
        except asyncio.QueueFull:
            pass

    def publish_frame(self, cam_id: int, frame: bytes):
        self._latest_frames[cam_id] = frame
        for q in list(self._subscribers.get(cam_id, ())):
            self._push(q, ("bytes", frame))

    def publish_status(self, cam_id: int, online: bool):
        if not online:
            self._latest_frames.pop(cam_id, None)
        payload = json.dumps({"type": "status", "camera_id": cam_id, "online": online})
        for q in list(self._subscribers.get(cam_id, ())):
            self._push(q, ("text", payload))

    def get_latest(self, cam_id: int) -> bytes | None:
        return self._latest_frames.get(cam_id)


live_hub = StreamHub()


class Recorder:
    def __init__(self, out_dir: Path):
        self.out_dir = out_dir
        self.proc: subprocess.Popen | None = None
        self.is_unc = str(self.out_dir).startswith(r"\\")
        self.temp_dir: Path | None = None

    def _sync_temp_to_dest(self):
        """Memindahkan file rekaman yang sudah selesai dari folder temp lokal ke tujuan akhir (misal XigmaNAS)."""
        if not self.temp_dir or not self.temp_dir.exists():
            return
        self.out_dir.mkdir(parents=True, exist_ok=True)
        for f in list(self.temp_dir.glob("rec_*.mp4")):
            try:
                sz = f.stat().st_size
                if sz >= 10240:  # Hanya pindahkan file valid >= 10 KB
                    dest = self.out_dir / f.name
                    shutil.move(str(f), str(dest))
                    log.info("Rekaman berhasil disimpan ke XigmaNAS: %s (%.1f KB)", dest.name, sz / 1024)
                else:
                    # File kosong/rusak (< 10 KB) dihapus
                    f.unlink(missing_ok=True)
            except Exception as e:
                log.warning("Gagal memindahkan file rekaman %s ke %s: %s", f.name, self.out_dir, e)

    def _start(self):
        self.out_dir.mkdir(parents=True, exist_ok=True)
        # Jika tujuan adalah UNC path (\\IP\share...), ffmpeg di Windows menolak segment -strftime.
        # Solusi handal: rekam ke folder temp lokal, lalu pindahkan secara otomatis.
        if self.is_unc:
            base_temp = Path(__file__).resolve().parent.parent / "temp_recordings"
            self.temp_dir = base_temp / f"rec_{int(time.time())}"
            self.temp_dir.mkdir(parents=True, exist_ok=True)
            output_pattern = str(self.temp_dir / "rec_%Y%m%d_%H%M%S.mp4")
        else:
            self.temp_dir = None
            output_pattern = str(self.out_dir / "rec_%Y%m%d_%H%M%S.mp4")

        cmd = [
            FFMPEG_BIN, "-hide_banner", "-loglevel", "warning",
            "-fflags", "nobuffer", "-probesize", "32", "-analyzeduration", "0",
            "-use_wallclock_as_timestamps", "1",
            "-f", "image2pipe", "-c:v", "mjpeg", "-i", "pipe:0",
            "-vf", f"fps={FPS}",
            "-c:v", "libx264", "-preset", "veryfast", "-tune", "zerolatency",
            "-crf", "28", "-pix_fmt", "yuv420p",
            "-g", str(FPS * 2),
            "-f", "segment", "-segment_time", str(SEGMENT_SECONDS),
            "-reset_timestamps", "1", "-strftime", "1",
            "-segment_format", "mp4",
            "-segment_format_options", "movflags=+faststart",
            output_pattern,
        ]
        self.proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)

    def _write(self, frame: bytes):
        if self.proc is None or self.proc.poll() is not None:
            raise RuntimeError("ffmpeg berhenti")
        self.proc.stdin.write(frame)
        self.proc.stdin.flush()

    def _stop(self):
        if self.proc is None:
            return
        try:
            self.proc.stdin.close()
            self.proc.wait(timeout=15)  # Beri waktu ffmpeg menutup file MP4 dengan rapi
        except Exception:
            self.proc.kill()
            self.proc.wait()
        finally:
            self.proc = None
            if self.is_unc:
                self._sync_temp_to_dest()
                if self.temp_dir and self.temp_dir.exists():
                    shutil.rmtree(self.temp_dir, ignore_errors=True)
            else:
                # Bersihkan file kosong (< 10 KB) di folder tujuan jika ada
                for f in self.out_dir.glob("rec_*.mp4"):
                    try:
                        if f.stat().st_size < 10240:
                            f.unlink(missing_ok=True)
                    except Exception:
                        pass

    async def start(self):
        await asyncio.to_thread(self._start)

    async def write(self, frame: bytes):
        await asyncio.to_thread(self._write, frame)

    async def stop(self):
        await asyncio.to_thread(self._stop)
