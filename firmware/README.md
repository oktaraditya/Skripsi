# CamCloud ESP32-CAM (firmware uji coba)

Sambung Wi-Fi, handshake ke server, lalu kirim frame JPEG lewat WebSocket terenkripsi (wss).

## Cara pakai
1. Pastikan server CamCloud dan `cloudflared tunnel` sedang berjalan di laptop.
2. Siapkan token: buat kamera lewat Swagger (`POST /api/cameras`), salin `device_token`.
3. Edit `src/config.h`: nama dan password Wi-Fi (harus 2,4 GHz), `SERVER_HOST` (alamat tunnel
   tanpa https://), dan `DEVICE_TOKEN`.
4. Buka folder ini di VS Code (folder tersendiri, bukan di dalam proyek esp32cam-rtsp), lalu:
   ```
   pio run -t upload
   pio device monitor
   ```
5. Tekan reset di ESP32-CAM. Log yang diharapkan: `Tersambung, IP ...`, `handshake -> HTTP 200`,
   `WebSocket tersambung`, lalu `frame terkirim: ...`.
6. Cek `GET /api/cameras` (online: true) dan folder `data\u<id>\c<id>\` di server.

Catatan: alamat tunnel berubah tiap tunnel dibuat ulang, jadi `SERVER_HOST` harus diubah dan
firmware diupload ulang.

## Belum diuji
Kode ini belum pernah dikompilasi maupun dijalankan di ESP32-CAM sungguhan. Pemeriksaan sertifikat
server dimatikan (`setInsecure`) untuk uji coba; untuk versi akhir perlu sertifikat root.
Mengupload firmware ini menimpa firmware RTSP sebelumnya.
