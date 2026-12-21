"""Backend CamCloud: akun, kamera, penerimaan frame, dan daftar rekaman."""
import asyncio
import logging
import re
import sqlite3
import subprocess
import time
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, Header, HTTPException, WebSocket
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

from . import recorder
from .config import (ALLOW_REGISTRATION, DATA_DIR, FFMPEG_BIN, FPS, IDLE_TIMEOUT,
                     MAX_FRAME_BYTES, SEGMENT_SECONDS)
from .db import conn, init_db
from .recorder import Recorder, live_hub
from .security import (camera_by_token, create_access_token, current_user,
                       hash_password, hash_token, new_device_token,
                       user_by_token, verify_password)

log = logging.getLogger("camcloud")
logging.basicConfig(level=logging.INFO)

# Sesi /ws/ingest aktif per cam_id -> (WebSocket, Event selesai cleanup)
_ingest_sessions: dict[int, tuple[WebSocket, asyncio.Event]] = {}


@asynccontextmanager
async def lifespan(_: FastAPI):
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    init_db()
    yield


app = FastAPI(title="CamCloud", lifespan=lifespan)


# ---------- model ----------
class Cred(BaseModel):
    username: str = Field(min_length=3, max_length=32, pattern=r"^[A-Za-z0-9_.-]+$")
    password: str = Field(min_length=8, max_length=128)


class CameraIn(BaseModel):
    name: str = Field(min_length=1, max_length=40)


class StorageLimitIn(BaseModel):
    limit_mb: int = Field(ge=100, le=102400)  # minimal 100 MB, maksimal 100 GB


# ---------- util ----------
def cam_dir(user_id: int, cam_id: int) -> Path:
    return DATA_DIR / f"u{user_id}" / f"c{cam_id}"


def touch(cam_id: int):
    with conn() as c:
        c.execute("UPDATE cameras SET last_seen=? WHERE id=?", (time.time(), cam_id))


def owned_camera(user_id: int, cam_id: int):
    with conn() as c:
        row = c.execute(
            "SELECT id FROM cameras WHERE id=? AND user_id=?", (cam_id, user_id)
        ).fetchone()
    if row is None:
        raise HTTPException(404, "Kamera tidak ditemukan")


def get_user_storage_limit(user_id: int) -> int:
    try:
        with conn() as c:
            row = c.execute("SELECT storage_limit_mb FROM users WHERE id=?", (user_id,)).fetchone()
            if row and row["storage_limit_mb"]:
                return int(row["storage_limit_mb"])
    except Exception as e:
        log.warning("get_user_storage_limit fallback: %s", e)
    return 1024  # default 1 GB


def get_user_storage_info(user_id: int):
    limit_mb = get_user_storage_limit(user_id)
    limit_bytes = limit_mb * 1024 * 1024
    user_root = DATA_DIR / f"u{user_id}"
    used_bytes = 0
    total_files = 0
    if user_root.exists():
        for f in user_root.glob("c*/*.mp4"):
            if f.is_file():
                sz = f.stat().st_size
                if sz >= 10240:
                    used_bytes += sz
                    total_files += 1
    used_mb = round(used_bytes / (1024 * 1024), 2)
    pct = round((used_bytes / limit_bytes) * 100, 1) if limit_bytes > 0 else 0.0
    return {
        "user_id": user_id,
        "used_bytes": used_bytes,
        "used_mb": used_mb,
        "limit_mb": limit_mb,
        "limit_bytes": limit_bytes,
        "percentage": min(100.0, pct),
        "total_files": total_files,
        "auto_delete_enabled": True,
    }


def enforce_user_storage_limit(user_id: int):
    """Poin 2 Revisi Dosen: Auto-delete rekaman terlama (FIFO) saat kuota penyimpanan penuh."""
    try:
        limit_mb = get_user_storage_limit(user_id)
        limit_bytes = limit_mb * 1024 * 1024
        user_root = DATA_DIR / f"u{user_id}"
        if not user_root.exists():
            return

        files = [f for f in user_root.glob("c*/*.mp4") if f.is_file()]
        # Bersihkan file kosong/rusak (< 10 KB) lebih dulu
        clean_files = []
        for f in files:
            if f.stat().st_size < 10240:
                try:
                    f.unlink(missing_ok=True)
                    f.with_suffix(".indexed").unlink(missing_ok=True)
                except Exception:
                    pass
            else:
                clean_files.append(f)

        # Urutkan berdasarkan waktu modifikasi ascending (file tertua paling depan)
        clean_files.sort(key=lambda x: x.stat().st_mtime)

        total_used = sum(f.stat().st_size for f in clean_files)
        target_bytes = int(limit_bytes * 0.95)  # Sisakan 5% ruang bebas untuk rekaman berikutnya

        deleted_count = 0
        while total_used > target_bytes and clean_files:
            oldest = clean_files.pop(0)
            sz = oldest.stat().st_size
            try:
                oldest.unlink(missing_ok=True)
                oldest.with_suffix(".indexed").unlink(missing_ok=True)
                total_used -= sz
                deleted_count += 1
                log.info("Auto-delete FIFO: menghapus rekaman terlama %s (%.1f KB) untuk user %d",
                         oldest.name, sz / 1024, user_id)
            except Exception as e:
                log.warning("Gagal auto-delete file %s: %s", oldest, e)

        if deleted_count > 0:
            log.info("Auto-delete selesai: %d file terlama dihapus. Sisa storage: %.2f MB",
                     deleted_count, total_used / (1024 * 1024))
    except Exception as e:
        log.warning("enforce_user_storage_limit error: %s", e)



# ---------- akun ----------
@app.get("/api/health")
def health():
    return {"ok": True}


@app.post("/api/register", status_code=201)
def register(body: Cred):
    if not ALLOW_REGISTRATION:
        raise HTTPException(403, "Pendaftaran ditutup")
    try:
        with conn() as c:
            c.execute(
                "INSERT INTO users(username, pw_hash, created_at) VALUES(?,?,?)",
                (body.username, hash_password(body.password), time.time()),
            )
    except sqlite3.IntegrityError:
        raise HTTPException(409, "Username sudah dipakai")
    return {"ok": True}


@app.post("/api/login")
def login(body: Cred):
    with conn() as c:
        row = c.execute(
            "SELECT id, pw_hash FROM users WHERE username=?", (body.username,)
        ).fetchone()
    if row is None or not verify_password(body.password, row["pw_hash"]):
        raise HTTPException(401, "Username atau password salah")
    return {"access_token": create_access_token(row["id"]), "token_type": "bearer"}


# ---------- kamera ----------
@app.post("/api/cameras", status_code=201)
def add_camera(body: CameraIn, user=Depends(current_user)):
    token = new_device_token()
    with conn() as c:
        cur = c.execute(
            "INSERT INTO cameras(user_id, name, token_hash, created_at) VALUES(?,?,?,?)",
            (user["id"], body.name, hash_token(token), time.time()),
        )
        cam_id = cur.lastrowid
    cam_dir(user["id"], cam_id).mkdir(parents=True, exist_ok=True)
    # token hanya ditampilkan sekali; di database hanya disimpan hash-nya
    return {"id": cam_id, "name": body.name, "device_token": token}


@app.get("/api/cameras")
def list_cameras(user=Depends(current_user)):
    with conn() as c:
        rows = c.execute(
            "SELECT id, name, last_seen FROM cameras WHERE user_id=? ORDER BY id",
            (user["id"],),
        ).fetchall()
    return [
        {"id": r["id"], "name": r["name"], "last_seen": r["last_seen"],
         "online": r["id"] in recorder.active_cameras}
        for r in rows
    ]


@app.delete("/api/cameras/{cam_id}")
def delete_camera(cam_id: int, user=Depends(current_user)):
    owned_camera(user["id"], cam_id)
    if cam_id in recorder.active_cameras:
        raise HTTPException(400, "Kamera sedang aktif tersambung. Matikan kamera terlebih dahulu.")
    with conn() as c:
        c.execute("DELETE FROM cameras WHERE id=? AND user_id=?", (cam_id, user["id"]))
    return {"ok": True}


# ---------- rekaman & manajemen storage ----------
FILE_RE = re.compile(r"^rec_\d{8}_\d{6}\.mp4$")


@app.get("/api/user/storage")
def get_storage(user=Depends(current_user)):
    """Poin 1 & 3 Revisi Dosen: Ambil status kapasitas penyimpanan user."""
    enforce_user_storage_limit(user["id"])
    return get_user_storage_info(user["id"])


@app.put("/api/user/storage/limit")
def update_storage_limit(body: StorageLimitIn, user=Depends(current_user)):
    """Poin 3 Revisi Dosen: Manajemen & Extend Kapasitas Penyimpanan User."""
    with conn() as c:
        c.execute("UPDATE users SET storage_limit_mb=? WHERE id=?", (body.limit_mb, user["id"]))
    enforce_user_storage_limit(user["id"])
    return {
        "ok": True,
        "message": f"Kapasitas penyimpanan berhasil diubah ke {body.limit_mb} MB",
        "storage": get_user_storage_info(user["id"]),
    }


@app.get("/api/cameras/{cam_id}/recordings")
def list_recordings(cam_id: int, user=Depends(current_user)):
    owned_camera(user["id"], cam_id)
    raw_files = sorted(cam_dir(user["id"], cam_id).glob("rec_*.mp4"), reverse=True)
    online = cam_id in recorder.active_cameras
    files = []
    for i, f in enumerate(raw_files):
        sz = f.stat().st_size
        if online and i == 0:
            files.append(f)
        elif sz >= 10240:
            files.append(f)
        else:
            # File kosong/rusak (< 10 KB) otomatis dibersihkan
            try:
                f.unlink(missing_ok=True)
                f.with_suffix(".indexed").unlink(missing_ok=True)
            except Exception:
                pass
    recordings = []
    for i, f in enumerate(files):
        try:
            if f.is_file():
                recordings.append({
                    "name": f.name,
                    "size": f.stat().st_size,
                    "modified": f.stat().st_mtime,
                    "in_progress": online and i == 0,
                })
        except Exception:
            pass
    return recordings


def ensure_seekable(f: Path):
    """Pastikan video MP4 memiliki moov index (faststart) agar bisa di-seek (maju/mundur) di Android."""
    try:
        if not f.is_file() or f.stat().st_size < 10240:
            return
        tag_file = f.with_suffix(".indexed")
        if not tag_file.exists():
            tmp = f.with_suffix(".tmp.mp4")
            ret = subprocess.run(
                [FFMPEG_BIN, "-hide_banner", "-loglevel", "error", "-y", "-i", str(f),
                 "-c", "copy", "-movflags", "+faststart", str(tmp)],
                capture_output=True, timeout=10
            )
            if ret.returncode == 0 and tmp.is_file() and tmp.stat().st_size > 0:
                tmp.replace(f)
                tag_file.touch()
    except Exception as e:
        log.warning("Gagal memastikan index faststart video %s: %s", f, e)


@app.get("/api/cameras/{cam_id}/recordings/{name}")
def get_recording(cam_id: int, name: str, user=Depends(current_user)):
    owned_camera(user["id"], cam_id)
    if not FILE_RE.match(name):
        raise HTTPException(400, "Nama file tidak valid")
    f = cam_dir(user["id"], cam_id) / name
    if not f.is_file():
        raise HTTPException(404, "Rekaman tidak ditemukan")
    ensure_seekable(f)
    return FileResponse(f, media_type="video/mp4", filename=name)


# ---------- sisi kamera (ESP32) ----------
@app.post("/api/device/handshake")
def handshake(x_device_token: str = Header(...)):
    """Dipanggil kamera lebih dulu untuk memastikan tokennya sah, sebelum mengirim frame."""
    cam = camera_by_token(x_device_token)
    if cam is None:
        raise HTTPException(401, "Token kamera tidak valid")
    touch(cam["id"])
    return {"ok": True, "camera": cam["name"], "ws_path": "/ws/ingest",
            "fps": FPS, "segment_seconds": SEGMENT_SECONDS}


@app.websocket("/ws/ingest")
async def ingest(ws: WebSocket):
    """Kamera mengirim satu frame JPEG per pesan biner."""
    token = ws.headers.get("x-device-token") or ws.query_params.get("token")
    cam = camera_by_token(token) if token else None
    if cam is None:
        log.warning("Penolakan /ws/ingest: token perangkat tidak valid atau kosong")
        await ws.close(code=4401)
        return

    # Jika sesi lama dari kamera yang sama masih menggantung (misal akibat putus sinyal),
    # tutup koneksi lama dan tunggu cleanup selesai agar tidak tertolak 403 Forbidden saat reconnect.
    prev = _ingest_sessions.get(cam["id"])
    if prev is not None:
        old_ws, old_done = prev
        log.info("Kamera %s (%s) menyambung ulang; menutup sesi lama...", cam["id"], cam["name"])
        try:
            await old_ws.close(code=4000)
        except Exception:
            pass
        try:
            await asyncio.wait_for(old_done.wait(), timeout=5.0)
        except asyncio.TimeoutError:
            log.warning("Timeout menunggu penutupan sesi lama kamera %s", cam["id"])

    await ws.accept()
    done_event = asyncio.Event()
    session_entry = (ws, done_event)
    _ingest_sessions[cam["id"]] = session_entry

    rec = Recorder(cam_dir(cam["user_id"], cam["id"]))
    await rec.start()
    recorder.active_cameras.add(cam["id"])
    live_hub.publish_status(cam["id"], True)
    touch(cam["id"])
    log.info("kamera %s (%s) tersambung", cam["id"], cam["name"])
    frames, dropped, last_touch = 0, 0, time.monotonic()
    t_start = time.monotonic()
    bytes_total, max_write, max_gap, last_rx = 0, 0.0, 0.0, time.monotonic()
    reason = "tidak diketahui"
    try:
        while True:
            msg = await asyncio.wait_for(ws.receive(), timeout=IDLE_TIMEOUT)
            if msg["type"] == "websocket.disconnect":
                reason = f"kamera memutus koneksi (kode {msg.get('code')})"
                break
            data = msg.get("bytes")
            if data is None:
                continue  # abaikan pesan teks
            if len(data) > MAX_FRAME_BYTES or not data.startswith(b"\xff\xd8"):
                dropped += 1  # bukan JPEG valid atau terlalu besar
                continue
            t_rx = time.monotonic()
            max_gap = max(max_gap, t_rx - last_rx)  # jeda terpanjang antar frame yang diterima
            last_rx = t_rx
            live_hub.publish_frame(cam["id"], data)
            await rec.write(data)
            max_write = max(max_write, time.monotonic() - t_rx)  # waktu terlama menulis ke ffmpeg
            bytes_total += len(data)
            frames += 1
            if time.monotonic() - last_touch > 30:
                touch(cam["id"])
                last_touch = time.monotonic()
    except asyncio.TimeoutError:
        reason = f"tidak ada data selama {IDLE_TIMEOUT} detik"
    except RuntimeError as e:
        reason = f"perekam/ffmpeg berhenti: {e}"
    except Exception as e:  # noqa: BLE001 - catat apa pun penyebabnya
        reason = f"error: {e!r}"
    finally:
        if _ingest_sessions.get(cam["id"]) is session_entry:
            _ingest_sessions.pop(cam["id"], None)
            recorder.active_cameras.discard(cam["id"])
            live_hub.publish_status(cam["id"], False)
        await rec.stop()
        touch(cam["id"])
        done_event.set()
        dur = time.monotonic() - t_start
        log.info("kamera %s terputus setelah %.1f detik (frame=%d, ditolak=%d, %.1f KB, rata-rata %.1f KB/dtk, "
                 "jeda antar frame terlama %.1f dtk, tulis ke ffmpeg terlama %.0f ms). Alasan: %s",
                 cam["id"], dur, frames, dropped, bytes_total / 1024,
                 bytes_total / 1024 / max(dur, 0.1), max_gap, max_write * 1000, reason)
        # Poin 2 Revisi Dosen: Terapkan kuota penyimpanan dan auto-delete file terlama jika penuh
        enforce_user_storage_limit(cam["user_id"])


@app.websocket("/ws/stream/{cam_id}")
async def stream_camera(ws: WebSocket, cam_id: int):
    """WebSocket Frame Relay: meneruskan salinan frame JPEG kamera ke aplikasi pemantau."""
    auth_header = ws.headers.get("authorization") or ""
    token = auth_header[7:].strip() if auth_header.lower().startswith("bearer ") else ws.query_params.get("token")
    user = user_by_token(token) if token else None
    if user is None:
        await ws.close(code=4401)
        return

    with conn() as c:
        row = c.execute(
            "SELECT id, name FROM cameras WHERE id=? AND user_id=?", (cam_id, user["id"])
        ).fetchone()
    if row is None:
        await ws.close(code=4404)
        return

    await ws.accept()
    queue = live_hub.subscribe(cam_id)
    recv_task: asyncio.Task | None = None
    send_task: asyncio.Task | None = None
    try:
        online = cam_id in recorder.active_cameras
        await ws.send_json({"type": "status", "camera_id": cam_id, "online": online})
        if online:
            latest = live_hub.get_latest(cam_id)
            if latest:
                await ws.send_bytes(latest)

        recv_task = asyncio.create_task(ws.receive())
        send_task = asyncio.create_task(queue.get())
        while True:
            done, _ = await asyncio.wait(
                {recv_task, send_task},
                return_when=asyncio.FIRST_COMPLETED,
            )
            if recv_task in done:
                msg = recv_task.result()
                if msg["type"] == "websocket.disconnect":
                    break
                recv_task = asyncio.create_task(ws.receive())
            if send_task in done:
                kind, payload = send_task.result()
                if kind == "bytes":
                    await ws.send_bytes(payload)  # type: ignore[arg-type]
                else:
                    await ws.send_text(payload)  # type: ignore[arg-type]
                send_task = asyncio.create_task(queue.get())
    except Exception:
        pass
    finally:
        for t in (recv_task, send_task):
            if t is not None and not t.done():
                t.cancel()
        live_hub.unsubscribe(cam_id, queue)
