"""Perekam: frame JPEG dari kamera dimasukkan ke ffmpeg, hasilnya potongan video MP4.

Memakai subprocess biasa (bukan asyncio subprocess) supaya jalan juga di Windows.
Mendukung penyimpanan lokal maupun Network Share (UNC path / Mapped Drive).
"""
import asyncio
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
