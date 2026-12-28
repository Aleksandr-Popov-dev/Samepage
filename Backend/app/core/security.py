import asyncio
import hashlib
import secrets
from datetime import datetime
from uuid import UUID

import jwt
from argon2 import PasswordHasher, Type
from argon2.exceptions import VerifyMismatchError

from app.domain.errors import DomainError, ErrorCode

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


def access_user_id(token: str, secret: str) -> UUID:
    try:
        claims = jwt.decode(
            token,
            secret,
            algorithms=["HS256"],
            options={"require": ["sub", "type", "iat", "exp"]},
        )
        if (
            claims["type"] != "access"
            or type(claims["iat"]) is not int
            or type(claims["exp"]) is not int
            or claims["exp"] <= claims["iat"]
        ):
            raise DomainError(ErrorCode.INVALID_TOKEN)
        return UUID(claims["sub"])
    except jwt.ExpiredSignatureError:
        raise DomainError(ErrorCode.TOKEN_EXPIRED) from None
    except (jwt.InvalidTokenError, ValueError, TypeError, OverflowError):
        raise DomainError(ErrorCode.INVALID_TOKEN) from None


def hash_refresh_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()
