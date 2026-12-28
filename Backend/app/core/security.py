import asyncio
import hashlib
import secrets
from datetime import datetime
from uuid import UUID

import jwt
from argon2 import PasswordHasher, Type
from argon2.exceptions import VerifyMismatchError

_hasher = PasswordHasher(type=Type.ID)
_dummy_hash = _hasher.hash(secrets.token_bytes(32))


async def hash_password(password: str) -> str:
    return await asyncio.to_thread(_hasher.hash, password)


async def verify_password(password: str, password_hash: str | None) -> bool:
    try:
        return await asyncio.to_thread(
            _hasher.verify, password_hash or _dummy_hash, password
        )
    except VerifyMismatchError:
        return False


def create_access_token(
    user_id: UUID, issued_at: datetime, expires_in: int, secret: str
) -> str:
    issued = int(issued_at.timestamp())
    return jwt.encode(
        {
            "sub": str(user_id),
            "type": "access",
            "iat": issued,
            "exp": issued + expires_in,
        },
        secret,
        algorithm="HS256",
    )


def hash_refresh_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()
