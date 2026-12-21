# CamCloud Backend (Fase 1 dan 2)

Backend untuk skripsi: pengguna mendaftar, mendaftarkan kamera, kamera mengirim frame JPEG lewat
WebSocket, dan server menyimpannya sebagai potongan video MP4 per pengguna dan per kamera.

```
app/config.py     pengaturan (environment variable)
app/db.py         SQLite: tabel users dan cameras
app/security.py   hash password, token login (JWT), token kamera
app/recorder.py   frame JPEG -> ffmpeg -> potongan MP4
app/main.py       endpoint API dan WebSocket
tools/simulate_camera.py   simulator ESP32-CAM untuk menguji tanpa perangkat keras
```

## Menjalankan di Windows (PowerShell)

Prasyarat: Python 3.11 atau lebih baru, dan **ffmpeg** yang bisa dipanggil dari terminal
(`winget install Gyan.FFmpeg`, atau unduh dari ffmpeg.org lalu tambahkan ke PATH).
Cek dengan `ffmpeg -version`.

```powershell
cd camcloud-backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
pip install -r tools\requirements.txt

# untuk uji coba, potong rekaman tiap 10 detik (bawaan 60 detik)
$env:SEGMENT_SECONDS = "10"
uvicorn app.main:app --port 8000
```

Folder `data\` dibuat otomatis (database, kunci rahasia, dan rekaman).

## Mencoba lewat Swagger

1. Buka `http://localhost:8000/docs`.
2. `POST /api/register`, isi username dan password (minimal 8 karakter).
3. `POST /api/login`, salin `access_token`, klik tombol **Authorize** di kanan atas, tempel tokennya.
4. `POST /api/cameras` dengan nama kamera. Salin `device_token` dari hasilnya.
   Token ini hanya tampil sekali; di database hanya disimpan hash-nya.
5. Di terminal kedua (venv aktif), jalankan simulator:
   ```powershell
   python tools\simulate_camera.py --server http://localhost:8000 --token <DEVICE_TOKEN> --seconds 30
   ```
6. `GET /api/cameras` menampilkan `online: true` selama simulator jalan.
   `GET /api/cameras/{id}/recordings` menampilkan daftar file. File muncul di
   `data\u<id-pengguna>\c<id-kamera>\rec_*.mp4` dan bisa diputar dengan VLC.

## Endpoint

| Metode | Path | Keterangan |
|---|---|---|
| GET | `/api/health` | Cek status layanan backend |
| POST | `/api/register`, `/api/login` | Akun; login mengembalikan token (berlaku 72 jam) |
| POST/GET | `/api/cameras` | Tambah kamera (mengembalikan token kamera) / daftar kamera |
| DELETE | `/api/cameras/{id}` | Hapus kamera (saat kamera offline) |
| GET/PUT | `/api/user/storage`, `/api/user/storage/limit` | Status kuota logis & retensi FIFO / ubah batas kuota |
| GET | `/api/cameras/{id}/recordings` | Daftar rekaman milik kamera itu |
| GET | `/api/cameras/{id}/recordings/{nama}` | Unduh/putar rekaman (mendukung Range) |
| POST | `/api/device/handshake` | Kamera memeriksa token sebelum mengirim (header `X-Device-Token`) |
| WS | `/ws/ingest` | Kamera mengirim satu frame JPEG per pesan biner (header `X-Device-Token`, atau `?token=`) |
| WS | `/ws/stream/{id}` | WebSocket Frame Relay untuk *live streaming* JPEG biner ke aplikasi pemantau (JWT Bearer / `?token=`) |

## Pengaturan (environment variable)

`DATA_DIR`, `SEGMENT_SECONDS` (60), `FPS` (5), `TOKEN_HOURS` (72), `IDLE_TIMEOUT` (30),
`MAX_FRAME_BYTES` (307200), `ALLOW_REGISTRATION` (1), `SECRET_KEY` (otomatis dibuat bila kosong),
`FFMPEG_BIN` (ffmpeg).

## Catatan

- File dengan `in_progress: true` masih ditulis dan belum utuh; aplikasi sebaiknya tidak memutarnya.
- Satu kamera hanya boleh punya satu koneksi aktif (koneksi kedua ditolak).
- Frame yang bukan JPEG atau lebih besar dari `MAX_FRAME_BYTES` dibuang.

## Yang sudah dan belum diuji

Sudah diuji (Linux, Python 3.12): daftar, login, kesalahan autentikasi, tambah dan daftar kamera,
handshake, penerimaan frame dari simulator selama 25 detik (hasil 10 + 10 + 4,6 detik), unduhan
dengan Range, penolakan akses lintas pengguna, penolakan path traversal, penolakan frame tidak valid.

**Belum diuji:** di Windows, Dockerfile dan docker-compose.yml, ESP32-CAM sungguhan,
koneksi lewat internet atau tunnel, dan WebSocket terenkripsi (wss).

## Keterbatasan prototipe

Pendaftaran terbuka untuk siapa saja, belum ada pembatasan percobaan login, belum ada hapus
kamera atau rekaman, dan belum ada kuota penyimpanan per pengguna.
