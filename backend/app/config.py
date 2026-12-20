"""Pengaturan backend. Semua bisa diubah lewat environment variable."""
import os
import secrets
from pathlib import Path

DATA_DIR = Path(os.getenv("DATA_DIR", "./data")).resolve()

# Resolusi cerdas untuk DB_PATH:
# 1. Jika ada env DB_PATH, prioritaskan.
# 2. Jika ada camcloud.db di DATA_DIR (seperti di TrueNAS /data), pakai itu.
# 3. Jika ada di folder lokal project /data (seperti di PC Windows), pakai itu.
# 4. Default: taruh di DATA_DIR / "camcloud.db".
_LOCAL_DATA = Path(__file__).resolve().parent.parent / "data"
if os.getenv("DB_PATH"):
    DB_PATH = Path(os.getenv("DB_PATH")).resolve()
elif (DATA_DIR / "camcloud.db").exists():
    DB_PATH = DATA_DIR / "camcloud.db"
elif (_LOCAL_DATA / "camcloud.db").exists():
    DB_PATH = _LOCAL_DATA / "camcloud.db"
else:
    DB_PATH = DATA_DIR / "camcloud.db"

TOKEN_HOURS = int(os.getenv("TOKEN_HOURS", "72"))          # masa berlaku login aplikasi
SEGMENT_SECONDS = int(os.getenv("SEGMENT_SECONDS", "60"))    # panjang tiap file rekaman (60 detik = 1 menit)
FPS = int(os.getenv("FPS", "5"))                           # frame rate video hasil rekaman
MAX_FRAME_BYTES = int(os.getenv("MAX_FRAME_BYTES", str(300 * 1024)))
IDLE_TIMEOUT = int(os.getenv("IDLE_TIMEOUT", "30"))        # detik tanpa frame -> koneksi ditutup
ALLOW_REGISTRATION = os.getenv("ALLOW_REGISTRATION", "1") == "1"
FFMPEG_BIN = os.getenv("FFMPEG_BIN", "ffmpeg")


def load_secret_key() -> str:
    """Kunci penandatangan token login. Dibuat otomatis sekali, lalu disimpan di DATA_DIR."""
    env = os.getenv("SECRET_KEY")
    if env:
        return env
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    f = DATA_DIR / "secret.key"
    if not f.exists():
        f.write_text(secrets.token_hex(32))
    return f.read_text().strip()


SECRET_KEY = load_secret_key()
