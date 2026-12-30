from typing import Annotated, Literal
from uuid import UUID

from email_validator import validate_email
from pydantic import Field, SecretStr, StringConstraints, field_validator

from app.schemas.common import ApiModel


class RegisterRequest(ApiModel):
    email: Annotated[
        str, StringConstraints(strip_whitespace=True, max_length=254)
    ]
    username: Annotated[
        str,
        StringConstraints(
            strip_whitespace=True, pattern=r"^[a-zA-Z0-9_]{3,32}$"
        ),
    ]
    password: SecretStr = Field(min_length=8, max_length=128)

    @field_validator("email")
    @classmethod
    def check_email(cls, value: str) -> str:
        # Нормализованный адрес изменил бы регистр домена.
        validate_email(value, check_deliverability=False)
        return value


class LoginRequest(ApiModel):
    login: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1)
    ]
    password: SecretStr


class RefreshTokenRequest(ApiModel):
    refresh_token: SecretStr


class UserPublic(ApiModel):
    id: UUID
    username: str
    full_name: str
    avatar_url: str | None


class UserMe(UserPublic):
    email: str


class AuthResponse(ApiModel):
    access_token: str = Field(repr=False)
    refresh_token: str = Field(repr=False)
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    user: UserMe


class UpdateProfile(ApiModel):
    full_name: Annotated[
        str, StringConstraints(strip_whitespace=True, max_length=100, pattern=r"^[^\x00]*$")
    ]
