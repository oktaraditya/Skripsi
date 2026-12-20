import os
import random
import time
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent / "benchmark_files"
BIG_DIR = BASE_DIR / "file_besar"
SMALL_DIR = BASE_DIR / "file_kecil"

def main():
    print("=" * 60)
    print("  GENERATOR FILE PENGUJIAN NAS (SKRIPSI)")
    print("=" * 60)
    
    BIG_DIR.mkdir(parents=True, exist_ok=True)
    SMALL_DIR.mkdir(parents=True, exist_ok=True)
    
    # 1. FILE BESAR: 2.5 GB
    big_file_path = BIG_DIR / "file_besar_2.5GB.dat"
    target_bytes = int(2.5 * 1024 * 1024 * 1024)  # 2,684,354,560 bytes
    chunk_size = 4 * 1024 * 1024  # 4 MB chunk
    
    # Buat buffer acak 4 MB agar representatif (seperti file video mp4 terkompresi)
    chunk = os.urandom(chunk_size)
    
    if not big_file_path.exists() or big_file_path.stat().st_size != target_bytes:
        print(f"\n[1/2] Membuat File Besar: {big_file_path.name} (2.5 GB)...")
        t0 = time.time()
        written = 0
        with open(big_file_path, "wb") as f:
            while written < target_bytes:
                to_write = min(chunk_size, target_bytes - written)
                f.write(chunk[:to_write])
                written += to_write
        dt = time.time() - t0
        print(f"      SELESAI! Dibuat dalam {dt:.2f} detik ({target_bytes / (1024*1024*1024):.2f} GB).")
    else:
        print(f"\n[1/2] File Besar 2.5 GB sudah ada: {big_file_path}")

    # 2. FILE KECIL: 1000 file (100 KB - 500 KB) simulasi ESP32-CAM frame
    total_files = 1000
    existing_small = list(SMALL_DIR.glob("frame_*.jpg"))
    if len(existing_small) < total_files:
        print(f"\n[2/2] Membuat {total_files} File Kecil (100 KB - 500 KB) simulasi ESP32-CAM...")
        t0 = time.time()
        total_bytes = 0
        for i in range(1, total_files + 1):
            size = random.randint(100 * 1024, 500 * 1024)
            file_path = SMALL_DIR / f"frame_{i:04d}.jpg"
            # Buat file dummy simulasi jpeg
            f_chunk = os.urandom(min(size, 64 * 1024))
            with open(file_path, "wb") as f:
                rem = size
                while rem > 0:
                    w = min(len(f_chunk), rem)
                    f.write(f_chunk[:w])
                    rem -= w
            total_bytes += size
            if i % 250 == 0 or i == total_files:
                print(f"      Progres: {i}/{total_files} file dibuat...")
        dt = time.time() - t0
        print(f"      SELESAI! Dibuat dalam {dt:.2f} detik (Total: {total_bytes / (1024*1024):.2f} MB).")
    else:
        print(f"\n[2/2] File kecil ({len(existing_small)} file) sudah ada di {SMALL_DIR}")

    print("\n" + "=" * 60)
    print(f"SEMUA FILE UJI COBA SIAP DI:")
    print(f"-> {BASE_DIR}")
    print("=" * 60)

if __name__ == "__main__":
    main()

