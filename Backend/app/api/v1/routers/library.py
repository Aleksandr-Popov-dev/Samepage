from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query, Response

from app.api.book_upload import BookUploadRoute
from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.library import Library
from app.schemas.common import ErrorResponse, Page
from app.schemas.library import (
    LibraryItem,
    LibraryQuery,
    LibraryUpload,
    MatchedUpload,
    MatchRequest,
    MatchResult,
    ProgressUpdate,
    StatusUpdate,
    UploadResult,
)

router = APIRouter(tags=["library"], route_class=BookUploadRoute)


@router.get(
    "/me/library/current",
    responses={401: {"model": ErrorResponse}, 404: {"model": ErrorResponse}},
)
async def current_book(user: CurrentUser, service: Library) -> LibraryItem:
    return await service.current_book(user.id)


@router.get(
    "/me/library", responses={code: {"model": ErrorResponse} for code in (401, 422)}
)
async def library_list(
    query: Annotated[LibraryQuery, Query()], user: CurrentUser, service: Library
) -> Page[LibraryItem]:
    return await service.list_entries(user.id, query)


@router.post("/me/library/match")
async def match(
    body: MatchRequest, user: CurrentUser, service: Library
) -> MatchResult:
    return await service.match(user.id, body)


@router.post(
    "/me/library",
    status_code=201,
    responses={
        200: {"model": UploadResult},
        401: {"model": ErrorResponse},
        404: {"model": ErrorResponse},
        409: {"model": ErrorResponse},
        413: {"model": ErrorResponse},
        422: {"model": ErrorResponse},
    },
)
async def upload(
    body: LibraryUpload | MatchedUpload,
    response: Response,
    user: CurrentUser,
    service: Library,
) -> UploadResult:
    result = await service.upload(user.id, body)
    if result.duplicate:
        response.status_code = 200
    return result


@router.put(
    "/me/library/{book_id}/progress",
    responses={code: {"model": ErrorResponse} for code in (401, 404, 422)},
)
async def update_progress(
    book_id: UUID, body: ProgressUpdate, user: CurrentUser, service: Library
) -> LibraryItem:
    return await service.update_progress(user.id, book_id, body)


@router.patch(
    "/me/library/{book_id}",
    responses={code: {"model": ErrorResponse} for code in (401, 404, 422)},
)
async def update_status(
    book_id: UUID, body: StatusUpdate, user: CurrentUser, service: Library
) -> LibraryItem:
    return await service.update_status(user.id, book_id, body)


@router.delete(
    "/me/library/{book_id}", status_code=204,
    responses={code: {"model": ErrorResponse} for code in (401, 404, 422)},
)
async def delete_book(book_id: UUID, user: CurrentUser, service: Library) -> None:
    await service.delete_book(user.id, book_id)
