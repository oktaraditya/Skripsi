# CamCloud ESP32-CAM Firmware (Smart Provisioning)

Firmware untuk modul **AI-Thinker ESP32-CAM** berbasis **PlatformIO (Arduino framework)** yang mendukung konfigurasi nirkabel melalui *hotspot* Captive Portal (**`CamCloud-Setup`**) dan penyimpanan permanen pada **NVS Flash**, lalu mengirimkan aliran *frame* JPEG biner ke server backend via WebSocket (`/ws/ingest` melalui `ws://` atau `wss://`).

---

## Prasyarat

- **Perangkat Keras:**
  - Modul **AI-Thinker ESP32-CAM** (sensor OV2640 + PSRAM).
  - Programmer **ESP32-CAM-MB** (micro-USB) atau modul **USB-to-TTL (FTDI)** + catu daya 5V yang stabil.
- **Perangkat Lunak:**
  - **VS Code** dengan ekstensi **PlatformIO IDE** (atau PlatformIO CLI).
  - *Platform & library* otomatis terunduh sesuai `platformio.ini`: `espressif32@6.9.0` dan `links2004/WebSockets@^2.6.1`.

---

## Pemasangan Firmware (Flash)

1. Buka folder `firmware/` ini di VS Code (sebagai root proyek PlatformIO).
2. *(Opsional)* Periksa [src/config.h](src/config.h) bila ingin menyesuaikan parameter kamera bawaan (`CAM_FPS`, `FRAME_SIZE`, `JPEG_QUALITY`) atau nilai *fallback* awal. **Tidak wajib** mengisi SSID atau token di `config.h` jika akan diatur lewat *hotspot* `CamCloud-Setup`.
3. Hubungkan ESP32-CAM ke komputer:
   - **Menggunakan ESP32-CAM-MB:** langsung colok kabel USB; tekan tahan tombol `IO0` saat proses *connecting* bila gagal masuk mode *flash*.
   - **Menggunakan USB-to-TTL:** hubungkan `5V -> 5V`, `GND -> GND`, `TX -> U0R`, `RX -> U0T`, dan **jumper `IO0` (`GPIO 0`) ke `GND`** sebelum menekan tombol **RST** (lepas jumper `IO0-GND` setelah *upload* selesai, lalu tekan **RST** lagi).
4. Jalankan kompilasi, unggah *firmware*, dan buka *serial monitor* (`115200` baud):
   ```powershell
   pio run -t upload
   pio device monitor
   ```
   > `platformio.ini` sudah menyetel `monitor_dtr = 0` dan `monitor_rts = 0` agar board tidak terus-menerus ter-*reset* saat *serial monitor* dibuka.

---

## Cara Pakai (Smart Provisioning `CamCloud-Setup`)

### 1. Memicu Mode Hotspot Setup
ESP32-CAM akan otomatis memancarkan *hotspot* Wi-Fi bernama **`CamCloud-Setup-XXXX`** (tanpa *password*, `XXXX` adalah 4 digit akhir alamat MAC) apabila salah satu kondisi berikut terjadi:
- Konfigurasi pada NVS Flash masih kosong / masih berisi *placeholder* dan belum bisa terhubung ke server.
- Gagal terhubung ke router Wi-Fi dalam **25 detik**.
- Gagal melakukan *handshake* (`POST /api/device/handshake`) sebanyak **5 kali berturut-turut** (misal saat link Cloudflare Tunnel berubah).
- **Double Reset:** tekan tombol **`RST` 2 kali** berturut-turut (jeda di bawah 5 detik setelah *boot*).

### 2. Mengisi Konfigurasi dari Ponsel
1. Pastikan server backend CamCloud (dan `cloudflared tunnel` jika pakai HTTPS) sudah berjalan, lalu buat kamera di aplikasi Android CamCloud untuk menyalin **Device Token**.
2. Di ponsel Android/iPhone, hubungkan Wi-Fi ke **`CamCloud-Setup-XXXX`**.
3. Halaman **CamCloud Setup** (Captive Portal) akan terbuka otomatis. Jika tidak muncul, buka browser dan akses **`http://192.168.4.1`**.
4. Isi formulir:
   - **SSID Wi-Fi:** pilih dari daftar *scan* atau ketik manual *(wajib jaringan **2,4 GHz**; ESP32-CAM tidak mendukung 5 GHz)*.
   - **Password Wi-Fi:** kata sandi Wi-Fi.
   - **Alamat Host Server / Tunnel:** isi host **tanpa** `https://` dan **tanpa** `/` di akhir (contoh: `abc-xyz.trycloudflare.com` untuk tunnel port 443 SSL, atau `192.168.1.100:8000` untuk backend lokal non-SSL).
   - **Token Kamera (Device Token):** tempel token kamera dari aplikasi Android.
5. Tekan **SIMPAN & HUBUNGKAN KAMERA**. Pengaturan disimpan permanen di NVS Flash dan ESP32-CAM akan *restart* otomatis untuk mulai *streaming* ke server.

---

## Arti Indikator LED Merah (`GPIO 33`, *Active-LOW*)

| Pola LED | Status Perangkat |
|---|---|
| Berkedip cepat (`250 ms`) | **Mode Hotspot Setup** (`CamCloud-Setup-XXXX` aktif menunggu konfigurasi di `http://192.168.4.1`) |
| Berkedip sedang (`500 ms`) | **Mode Station** — sedang menyambung ke router Wi-Fi |
| **Mati** | Tersambung ke Wi-Fi & server WebSocket (`/ws/ingest`) dan aktif mengirim *frame* JPEG |

---

## Pengaturan Kualitas Video (`src/config.h`)

- `CAM_FPS`: laju tangkapan gambar bawaan `5` FPS.
- `FRAME_SIZE`: resolusi bawaan `FRAMESIZE_QVGA` (`320x240`), dapat dinaikkan ke `FRAMESIZE_VGA` (`640x480`) bila jaringan Wi-Fi dan *bandwidth* stabil.
- `JPEG_QUALITY`: tingkat kompresi JPEG bawaan `15` (rentang `10` = kualitas tertinggi/ukuran besar hingga `63` = kompresi maksimal/ukuran kecil).
