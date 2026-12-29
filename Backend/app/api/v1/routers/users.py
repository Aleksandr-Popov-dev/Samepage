from fastapi import APIRouter

from app.api.dependencies.auth import Auth, CurrentUser
from app.schemas.auth import UserMe
from app.schemas.common import ErrorResponse

router = APIRouter(
    prefix="/users", tags=["users"], responses={401: {"model": ErrorResponse}}
)


@router.get("/me")
async def profile(user: CurrentUser, service: Auth) -> UserMe:
    return service.profile(user)
