@echo off
title Sinkronisasi File Backend ke TrueNAS SCALE
color 0A
setlocal enabledelayedexpansion

echo ============================================================
echo   SINKRONISASI UPDATE BACKEND CAMCLOUD KE TRUENAS SCALE
echo ============================================================
echo.

set "DEFAULT_IP=192.168.101.4"
set "DEFAULT_SHARE=camcloud"

echo Masukkan IP TrueNAS SCALE Anda (Tekan ENTER jika %DEFAULT_IP%):
set /p TARGET_IP="IP Server [%DEFAULT_IP%]: "
if "!TARGET_IP!"=="" set "TARGET_IP=%DEFAULT_IP%"

echo Masukkan Nama Share SMB TrueNAS (Tekan ENTER jika %DEFAULT_SHARE%):
set /p TARGET_SHARE="Nama Share [%DEFAULT_SHARE%]: "
if "!TARGET_SHARE!"=="" set "TARGET_SHARE=%DEFAULT_SHARE%"

set "DEST_DIR=\\!TARGET_IP!\\!TARGET_SHARE!\code"

echo.
echo [1/3] Menghubungkan ke folder code di TrueNAS (%DEST_DIR%)...
if not exist "%DEST_DIR%" (
    echo.
    echo PERINGATAN: Folder %DEST_DIR% belum terbaca langsung.
    echo Mencoba menghubungkan network share...
    net use \\!TARGET_IP!\\!TARGET_SHARE! /persistent:no >nul 2>&1
)

if not exist "%DEST_DIR%" (
    echo.
    echo [GAGAL] Tidak dapat mengakses %DEST_DIR%.
    echo Pastikan:
    echo 1. PC TrueNAS sudah menyala dan IP-nya benar.
    echo 2. Service SMB di TrueNAS aktif dan folder share bisa dibuka di Windows Explorer.
    echo.
    pause
    exit /b 1
)

echo [2/3] Menyalin file backend terbaru (FIFO, Kuota, Faststart, 60s, Live Stream) ke TrueNAS...
xcopy /E /I /Y "%~dp0..\backend\app" "%DEST_DIR%\app"
copy /Y "%~dp0..\backend\requirements.txt" "%DEST_DIR%\requirements.txt"

echo.
echo ============================================================
echo [SUKSES 3/3] Seluruh file backend terbaru berhasil disalin!
echo.
echo Langkah berikutnya di TrueNAS WebGUI:
echo 1. Buka Apps di TrueNAS WebGUI.
echo 2. Klik titik tiga pada aplikasi CamCloud -> Pilih 'Restart'.
echo 3. Cek log kontainer tunnel untuk menyalin URL trycloudflare.com baru.
echo ============================================================
echo.
pause
