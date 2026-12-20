# CamCloud — Tugas Akhir (Private Cloud Storage & ESP32-CAM NAS ZFS)

Repository ini berisi komponen kode sumber, konfigurasi, dan dokumen draf laporan Tugas Akhir:

> **Rancang Bangun Network Attached Storage untuk Perluasan Kapasitas Penyimpanan Kamera IoT ESP32-CAM dan Komparasi Performa TrueNAS SCALE serta XigmaNAS**

## Struktur Direktori

- **`backend/`** — Server backend **FastAPI**, **FFmpeg**, manajemen basis data **SQLite**, mekanisme kuota logis serta retensi otomatis **FIFO**, dan penyimpanan terpusat ke **NAS ZFS** melalui protokol **SMB**.
- **`firmware/`** — Firmware **ESP32-CAM** (PlatformIO) dengan fitur **Smart Provisioning** (*hotspot* `CamCloud-Setup` + Captive Portal NVS Flash) dan pengiriman *frame* JPEG via WebSocket (`/ws/ingest`). *(Atur parameter awal pada `firmware/src/config.h` atau melalui portal Wi-Fi `CamCloud-Setup`.)*
- **`mobile/`** — Aplikasi pemantau Android berbasis **Flutter** (autentikasi akun, manajemen kamera, pemutaran rekaman MP4 *seekable* via HTTP Range Request, dan pemantauan kuota logis/FIFO).
- **`scripts/`** — Skrip utilitas lokal, Docker Compose TrueNAS SCALE (`truenas-docker-compose.yml`), dan pembangkit berkas uji.
- **`docs/`** — Draf laporan Tugas Akhir terbaru (`draf_revisi_terbaru.docx` & `.pdf`), diagram Draw.io + PNG (`diagram_bab3/`), dan berkas sitasi (`referensi_bab2_mendeley.ris`).

## Catatan Keamanan

Seluruh kredensial Wi-Fi, *device token*, basis data lokal (`camcloud.db`), dan kunci JWT (`secret.key`) telah dikecualikan melalui `.gitignore` serta diganti menjadi nilai *placeholder* pada `firmware/src/config.h`.
