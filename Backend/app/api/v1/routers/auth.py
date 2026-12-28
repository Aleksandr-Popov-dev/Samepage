from fastapi import APIRouter

from app.api.dependencies.auth import Auth
from app.schemas.auth import AuthResponse, LoginRequest, RegisterRequest
from app.schemas.common import ErrorResponse

router = APIRouter(
    prefix="/auth",
    tags=["auth"],
    responses={
        422: {"model": ErrorResponse},
    },
)


@router.post(
    "/register", status_code=201, responses={409: {"model": ErrorResponse}}
)
async def register(body: RegisterRequest, service: Auth) -> AuthResponse:
    return await service.register(
        body.email, body.username, body.password.get_secret_value()
    )


@router.post("/login", responses={401: {"model": ErrorResponse}})
async def login(body: LoginRequest, service: Auth) -> AuthResponse:
    return await service.login(body.login, body.password.get_secret_value())
