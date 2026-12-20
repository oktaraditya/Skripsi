@echo off
title CamCloud - Demo Lokal Laptop (Tanpa NAS)
color 0B
setlocal enabledelayedexpansion

echo ============================================================
echo   CAMCLOUD - MODE DEMO LOKAL LAPTOP (UNTUK BIMBINGAN)
echo ============================================================
echo.
echo Mode ini menjalankan backend dan Cloudflare Tunnel langsung
echo dari disk laptop Anda, TANPA membutuhkan koneksi ke PC NAS.
echo.
echo Database: %~dp0camcloud-backend\data\camcloud.db
echo Storage : %~dp0camcloud-backend\data (Lokal Laptop)
echo.

cd /d "%~dp0camcloud-backend"

set "DATA_DIR=%~dp0camcloud-backend\data"
set "DB_PATH=%~dp0camcloud-backend\data\camcloud.db"
set "SEGMENT_SECONDS=60"

:: 1. Jalankan Cloudflare Tunnel di jendela baru
echo [1/2] Menyalakan Cloudflare Tunnel...
start "Cloudflare Tunnel - SALIN LINK DI SINI" cmd /k "echo Menjalankan Cloudflare Tunnel... && echo Salin baris bertuliskan: https://...trycloudflare.com && echo lalu tempelkan ke aplikasi CamCloud di HP Anda. && echo ============================================================ && cloudflared tunnel --url http://127.0.0.1:8000"

:: 2. Jalankan Backend FastAPI
echo.
echo [2/2] Menyalakan Backend FastAPI...
echo ============================================================
echo   BACKEND AKTIF DI LAPTOP!
echo   Buka aplikasi CamCloud di HP dan login dengan akun Anda.
echo ============================================================
echo.
call .venv\Scripts\activate.bat
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000

pause
