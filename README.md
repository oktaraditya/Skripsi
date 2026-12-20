# CamCloud — Tugas Akhir (Private Cloud Storage & ESP32-CAM NAS ZFS)

Repository ini berisi komponen kode sumber, konfigurasi, dan dokumen draf laporan Tugas Akhir:

> **Rancang Bangun Network Attached Storage untuk Perluasan Kapasitas Penyimpanan Kamera IoT ESP32-CAM dan Komparasi Performa TrueNAS SCALE serta XigmaNAS**

## Struktur Direktori

- **`backend/`** — Server backend **FastAPI**, **FFmpeg**, manajemen basis data **SQLite**, manajemen kuota logis serta retensi otomatis **FIFO**, dan penyimpanan segmen video MP4 ke **NAS ZFS** melalui protokol **SMB** (lihat [backend/README.md](backend/README.md)).
- **`firmware/`** — Firmware **ESP32-CAM** (PlatformIO) dengan fitur **Smart Provisioning** (*hotspot* `CamCloud-Setup` + Captive Portal NVS Flash) dan pengiriman *frame* JPEG via WebSocket (`/ws/ingest`) (lihat [firmware/README.md](firmware/README.md)).
- **`mobile/`** — Aplikasi pemantau Android berbasis **Flutter** (autentikasi akun, manajemen kamera, pemutaran rekaman MP4 melalui HTTP Range Request, dan pemantauan kuota logis/FIFO) (lihat [mobile/README.md](mobile/README.md)).
- **`scripts/`** — Skrip utilitas lokal Windows (`.bat`), konfigurasi Docker Compose TrueNAS SCALE (`truenas-docker-compose.yml`), dan pembangkit berkas uji (`generate_test_files.py`).
- **`docs/`** — Draf laporan Tugas Akhir terbaru (`draf_revisi_terbaru.docx` & `.pdf`), diagram Draw.io + PNG (`diagram_bab3/`), dan berkas sitasi (`referensi_bab2_mendeley.ris`).

## Alur Menjalankan Sistem (End-to-End)

1. **Siapkan Penyimpanan NAS & Backend (`backend/` / `scripts/`):**
   - Pasang *share* SMB dari TrueNAS SCALE / XigmaNAS (atau arahkan `DATA_DIR` ke folder lokal saat pengujian di laptop memakai `scripts/DEMO_APLIKASI_DI_LAPTOP.bat`).
   - Jalankan backend FastAPI pada port `8000` (`uvicorn app.main:app --port 8000`) dan jalankan `cloudflared tunnel --url http://127.0.0.1:8000` bila ingin diakses dari luar jaringan lokal.
2. **Siapkan Aplikasi Mobile (`mobile/`):**
   - Jalankan aplikasi Flutter di perangkat Android (`flutter pub get && flutter run`).
   - Buka menu **Pengaturan Server**, masukkan URL Cloudflare Tunnel (`https://...trycloudflare.com`) atau IP lokal backend (`http://<ip-laptop>:8000`), lalu uji koneksi (`/api/health`).
   - Daftarkan akun, masuk, dan tekan **+ Tambah Kamera** untuk memperoleh **`Device Token`** kamera baru.
3. **Pasang & Konfigurasi Firmware ESP32-CAM (`firmware/`):**
   - Unggah firmware ke modul ESP32-CAM menggunakan **VS Code + PlatformIO** (`pio run -t upload`).
   - Sambungkan ponsel ke *hotspot* **`CamCloud-Setup-XXXX`**, buka `http://192.168.4.1`, lalu masukkan SSID Wi-Fi 2,4 GHz, *password*, host server/tunnel (tanpa `https://`), serta `Device Token` dari aplikasi Android.
   - Setelah tersimpan ke NVS Flash, ESP32-CAM akan otomatis melakukan *handshake* (`/api/device/handshake`) dan mengalirkan *frame* JPEG ke `/ws/ingest` untuk direkam menjadi berkas MP4 berdurasi 60 detik di NAS.

## Catatan Keamanan

Seluruh kredensial Wi-Fi, *device token*, basis data lokal (`camcloud.db`), dan kunci JWT (`secret.key`) telah dikecualikan melalui `.gitignore` serta diganti menjadi nilai *placeholder* pada `firmware/src/config.h`.
