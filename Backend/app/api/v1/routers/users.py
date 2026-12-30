from typing import Annotated

from fastapi import APIRouter, Query, UploadFile

from app.api.dependencies.auth import Auth, CurrentUser
from app.api.dependencies.friends import Friends
from app.domain.avatar import MAX_AVATAR_BYTES
from app.schemas.auth import UpdateProfile, UserMe
from app.schemas.common import ErrorResponse, Page
from app.schemas.friends import SearchQuery, UserProfile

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


@router.get("/search", responses={422: {"model": ErrorResponse}})
async def search(
    user: CurrentUser, friends: Friends, query: Annotated[SearchQuery, Query()]
) -> Page[UserProfile]:
    return await friends.profiles(user, query.limit, query.offset, query.q)
