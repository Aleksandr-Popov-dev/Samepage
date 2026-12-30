from typing import Annotated

from fastapi import Depends

from app.api.dependencies.auth import Auth
from app.api.dependencies.session import Session
from app.repositories.friends import FriendsRepository
from app.services.friends import FriendsService


async def service(session: Session, auth: Auth) -> FriendsService:
    return FriendsService(FriendsRepository(session), auth)


Friends = Annotated[FriendsService, Depends(service)]
