# CamCloud Mobile App (Flutter)

Aplikasi klien Android berbasis **Flutter** (`camcloud_app`) untuk mengelola akun, mendaftarkan kamera ESP32-CAM, memantau daftar segmen rekaman video MP4 dari server NAS, memutar rekaman (*playback*), serta memantau kapasitas kuota logis dan status retensi otomatis **FIFO**.

## Prasyarat

- **Flutter SDK** (kompatibel dengan Dart SDK `^3.7.2`).
- Perangkat Android fisik (dengan *USB Debugging*) atau Android Emulator.
- Dependensi utama (`pubspec.yaml`): `http`, `shared_preferences`, `video_player`, dan `intl`.

## Pemasangan & Menjalankan Aplikasi

```powershell
cd mobile
flutter pub get
flutter run
```

Untuk membangun berkas APK rilis:

```powershell
flutter build apk --release
```

## Cara Pakai

1. Buka aplikasi, lalu tekan tombol konfigurasi **Server** di bagian atas halaman *Login* untuk mengisi alamat backend:
   - Akses jarak jauh via Cloudflare Tunnel: `https://xxxx.trycloudflare.com`
   - Akses jaringan lokal (LAN): `http://<IP-SERVER>:8000`
2. Tekan **Uji Koneksi** untuk memastikan endpoint `/api/health` merespons normal, lalu tekan **Simpan**.
3. Lakukan **Daftar** akun baru atau **Masuk** menggunakan akun yang sudah dibuat.
4. Di halaman daftar kamera, tekan **+ Tambah Kamera** untuk membuat kamera baru dan menyalin **`X-Device-Token`** yang akan dimasukkan pada portal setup ESP32-CAM (`CamCloud-Setup`).
5. Pilih tombol **Live Stream** pada kartu kamera untuk memantau siaran langsung *real-time* via WebSocket (`/ws/stream`), atau tekan **Lihat Rekaman** untuk memutar arsip segmen MP4 berdurasi 60 detik, dan buka menu **Kuota** untuk memantau penggunaan ruang simpan logis dan batas kuota akun.
