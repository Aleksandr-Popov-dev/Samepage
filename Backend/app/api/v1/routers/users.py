from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query, Response, UploadFile

from app.api.dependencies.auth import Auth, CurrentUser
from app.api.dependencies.friends import Friends
from app.api.dependencies.library import Library
from app.domain.avatar import MAX_AVATAR_BYTES
from app.schemas.auth import UpdateProfile, UserMe
from app.schemas.common import ErrorResponse, Page
from app.schemas.friends import SearchQuery, UserProfile
from app.schemas.library import (
    AddFromLibrary,
    LibraryItem,
    LibraryQuery,
    OtherLibraryItem,
)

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


@router.get("/{user_id}", responses={404: {"model": ErrorResponse}})
async def other_profile(
    user_id: UUID, user: CurrentUser, friends: Friends
) -> UserProfile:
    return await friends.profile(user, user_id)


@router.get("/{user_id}/library", responses={404: {"model": ErrorResponse}})
async def other_library(
    user_id: UUID, user: CurrentUser, library: Library,
    query: Annotated[LibraryQuery, Query()],
) -> Page[OtherLibraryItem]:
    return await library.list_entries(user_id, query, viewer=user.id)


@router.post(
    "/{user_id}/library/{book_id}",
    responses={201: {"model": LibraryItem}, 404: {"model": ErrorResponse}},
)
async def add_from_library(
    user_id: UUID, book_id: UUID, body: AddFromLibrary,
    user: CurrentUser, library: Library, response: Response,
) -> LibraryItem:
    item, created = await library.add_from_library(user.id, user_id, book_id, body)
    if created:
        response.status_code = 201
    return item
