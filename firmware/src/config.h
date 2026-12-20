#pragma once

// ===== UBAH BAGIAN INI SEBELUM UPLOAD (atau atur lewat hotspot CamCloud-Setup) =====
#define WIFI_SSID    "YOUR_WIFI_SSID"
#define WIFI_PASS    "YOUR_WIFI_PASSWORD"

// Alamat server TANPA "https://" dan tanpa garis miring.
// Contoh: empat-kata-acak.trycloudflare.com  (berubah tiap tunnel dibuat ulang)
#define SERVER_HOST  "YOUR_TUNNEL.trycloudflare.com"

// device_token dari POST /api/cameras
#define DEVICE_TOKEN "YOUR_DEVICE_TOKEN"

// ===== PENGATURAN VIDEO =====
#define CAM_FPS       5                  // frame per detik yang dikirim
#define FRAME_SIZE    FRAMESIZE_QVGA     // 320x240; naikkan ke FRAMESIZE_VGA (640x480) kalau lancar
#define JPEG_QUALITY  15                 // 10 = terbaik/besar ... 63 = terburuk/kecil
