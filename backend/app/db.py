"""Database SQLite: tabel pengguna dan kamera."""
import sqlite3
from contextlib import contextmanager

from .config import DB_PATH

SCHEMA = """
CREATE TABLE IF NOT EXISTS users(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT UNIQUE NOT NULL,
  pw_hash TEXT NOT NULL,
  created_at REAL NOT NULL,
  storage_limit_mb INTEGER DEFAULT 1024
);
CREATE TABLE IF NOT EXISTS cameras(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id),
  name TEXT NOT NULL,
  token_hash TEXT UNIQUE NOT NULL,
  created_at REAL NOT NULL,
  last_seen REAL
);
"""


@contextmanager
def conn():
    c = sqlite3.connect(DB_PATH, timeout=10)
    c.row_factory = sqlite3.Row
    try:
        yield c
        c.commit()
    finally:
        c.close()


def init_db():
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    with conn() as c:
        c.executescript(SCHEMA)
        # Migrasi otomatis jika kolom storage_limit_mb belum ada di database lama
        try:
            c.execute("ALTER TABLE users ADD COLUMN storage_limit_mb INTEGER DEFAULT 1024")
        except sqlite3.OperationalError:
            pass

