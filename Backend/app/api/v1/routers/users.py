from fastapi import APIRouter, UploadFile

from app.api.dependencies.auth import Auth, CurrentUser
from app.domain.avatar import MAX_AVATAR_BYTES
from app.schemas.auth import UpdateProfile, UserMe
from app.schemas.common import ErrorResponse

router = APIRouter(
    prefix="/users", tags=["users"], responses={401: {"model": ErrorResponse}}
)


@router.get("/me")
async def profile(user: CurrentUser, service: Auth) -> UserMe:
    return service.profile(user)


@router.patch("/me", responses={422: {"model": ErrorResponse}})
async def update_profile(
    body: UpdateProfile, user: CurrentUser, service: Auth
) -> UserMe:
    return await service.update_name(user, body.full_name)


@router.put("/me/avatar", responses={422: {"model": ErrorResponse}})
async def upload_avatar(
    file: UploadFile, user: CurrentUser, service: Auth
) -> UserMe:
    return await service.replace_avatar(user, await file.read(MAX_AVATAR_BYTES + 1))
