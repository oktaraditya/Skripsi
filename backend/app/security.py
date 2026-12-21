"""Keamanan: hash password, token login (JWT), dan token kamera."""
import hashlib
import hmac
import os
import secrets
import time

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import SECRET_KEY, TOKEN_HOURS
from .db import conn

_bearer = HTTPBearer(auto_error=False)


# ---- password ----
def hash_password(password: str) -> str:
    salt = os.urandom(16)
    h = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1)
    return f"scrypt${salt.hex()}${h.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        _, salt_hex, h_hex = stored.split("$")
        h = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt_hex), n=2**14, r=8, p=1)
        return hmac.compare_digest(h.hex(), h_hex)
    except ValueError:
        return False


# ---- token login aplikasi ----
def create_access_token(user_id: int) -> str:
    payload = {"sub": str(user_id), "exp": int(time.time()) + TOKEN_HOURS * 3600}
    return jwt.encode(payload, SECRET_KEY, algorithm="HS256")


def user_by_token(token: str) -> dict | None:
    """Verifikasi JWT dan kembalikan data pengguna atau None jika tidak valid."""
    if not token:
        return None
    try:
        data = jwt.decode(token, SECRET_KEY, algorithms=["HS256"])
        user_id = int(data["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        return None
    with conn() as c:
        row = c.execute("SELECT id, username FROM users WHERE id=?", (user_id,)).fetchone()
    return dict(row) if row is not None else None


def current_user(cred: HTTPAuthorizationCredentials | None = Depends(_bearer)):
    if cred is None:
        raise HTTPException(401, "Perlu login")
    user = user_by_token(cred.credentials)
    if user is None:
        raise HTTPException(401, "Token tidak valid atau kedaluwarsa atau pengguna tidak ditemukan")
    return user


# ---- token kamera ----
def new_device_token() -> str:
    return secrets.token_urlsafe(32)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def camera_by_token(token: str):
    with conn() as c:
        return c.execute(
            "SELECT id, user_id, name FROM cameras WHERE token_hash=?", (hash_token(token),)
        ).fetchone()
