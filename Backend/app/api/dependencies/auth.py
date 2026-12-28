from typing import Annotated

from fastapi import Depends, Request

from app.api.dependencies.session import Session
from app.repositories.auth import AuthRepository
from app.services.auth import AuthService


async def get_auth_service(request: Request, session: Session) -> AuthService:
    return AuthService(AuthRepository(session), request.app.state.settings)


Auth = Annotated[AuthService, Depends(get_auth_service)]
