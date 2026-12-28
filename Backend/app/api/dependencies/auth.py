from typing import Annotated

from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.api.dependencies.session import Session
from app.domain.errors import DomainError, ErrorCode
from app.models import User
from app.repositories.auth import AuthRepository
from app.services.auth import AuthService


async def get_auth_service(request: Request, session: Session) -> AuthService:
    return AuthService(AuthRepository(session), request.app.state.settings)


Auth = Annotated[AuthService, Depends(get_auth_service)]

bearer = HTTPBearer(auto_error=False)


async def get_current_user(
    request: Request,
    service: Auth,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(bearer)
    ],
) -> User:
    headers = request.headers.getlist("authorization")
    if not headers:
        raise DomainError(ErrorCode.NOT_AUTHENTICATED)
    if credentials is None or len(headers) != 1:
        raise DomainError(ErrorCode.INVALID_TOKEN)
    return await service.current_user(credentials.credentials)


CurrentUser = Annotated[User, Depends(get_current_user)]
