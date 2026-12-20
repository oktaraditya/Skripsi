@echo off
title CamCloud - XigmaNAS Server Bridge
color 0A
setlocal enabledelayedexpansion

echo ============================================================
echo   CAMCLOUD - XIGMANAS CLOUD BRIDGE (UNTUK BIMBINGAN SKRIPSI)
echo ============================================================
echo.

:: 1. Hubungkan Mapped Drive Z: ke XigmaNAS (192.168.101.4)
echo [1/3] Menghubungkan Drive Z: ke XigmaNAS \\192.168.101.4\share...
net use Z: /delete /y >nul 2>&1
net use Z: \\192.168.101.4\share /persistent:yes
if errorlevel 1 (
    echo.
    echo Gagal mapping drive Z:. Menggunakan jalur UNC langsung...
    set "TARGET_DIR=\\192.168.101.4\share\data"
) else (
    echo Drive Z: berhasil terhubung ke \\192.168.101.4\share!
    set "TARGET_DIR=Z:\data"
)

:: Pastikan folder data di XigmaNAS dibuat
echo [2/3] Memeriksa folder data di XigmaNAS (%TARGET_DIR%)...
if not exist "%TARGET_DIR%" (
    mkdir "%TARGET_DIR%"
)

cd /d "%~dp0camcloud-backend"

:: Database SQLite (akun dan token kamera) disimpan di disk lokal PC agar cepat dan bebas locking SMB
set "DB_PATH=%~dp0camcloud-backend\data\camcloud.db"

:: Folder penyimpanan video rekaman MP4 diarahkan langsung ke XigmaNAS
set "DATA_DIR=%TARGET_DIR%"

:: Durasi per potongan berkas rekaman video (dalam detik)
:: Contoh: 60 = 1 menit, 300 = 5 menit, 600 = 10 menit
set "SEGMENT_SECONDS=60" 

:: 2. Jalankan Cloudflare Tunnel di jendela baru
echo [3/3] Memulai Cloudflare Tunnel publik...
start "Cloudflare Tunnel (Salin Link Publik Disini)" cmd /k "echo Menjalankan Cloudflare Tunnel... && echo Cari baris bertuliskan: https://...trycloudflare.com && echo ============================================================ && cloudflared tunnel --url http://127.0.0.1:8000"

:: 3. Jalankan Backend FastAPI
echo.
echo ============================================================
echo   BACKEND CAMCLOUD AKTIF!
echo   Penyimpanan Fisik: Harddisk 256 GB XigmaNAS (%TARGET_DIR%)
echo ============================================================
echo.
call .venv\Scripts\activate.bat
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000

pause

