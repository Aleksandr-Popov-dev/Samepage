from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, Response, UploadFile

from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.library import Library
from app.api.dependencies.session import Session
from app.domain.covers import MAX_BYTES
from app.repositories.covers import CoverRepository
from app.schemas.common import ErrorResponse
from app.schemas.library import BookContentResponse, Cover
from app.services.covers import CoverService

router = APIRouter(prefix="/books", tags=["books"])


@router.get(
    "/{book_id}/content",
    responses={
        401: {"model": ErrorResponse},
        404: {"model": ErrorResponse},
        422: {"model": ErrorResponse},
    },
)
async def book_content(
    book_id: UUID, user: CurrentUser, service: Library
) -> BookContentResponse:
    return await service.book_content(user.id, book_id)


async def covers(request: Request, session: Session) -> CoverService:
    return CoverService(CoverRepository(session), request.app.state.settings.media_root)


Covers = Annotated[CoverService, Depends(covers)]


@router.put(
    "/{book_id}/cover",
    responses={code: {"model": ErrorResponse} for code in (401, 404, 409, 413, 422)},
)
async def upload_cover(
    book_id: UUID,
    user: CurrentUser,
    service: Covers,
    file: UploadFile,
    request: Request,
) -> Cover:
    if len((await request.form()).multi_items()) != 1:
        raise HTTPException(422)
    return await service.put(user.id, book_id, await file.read(MAX_BYTES + 1))


@router.get(
    "/{book_id}/cover",
    response_class=Response,
    responses={
        200: {"content": {"image/jpeg": {}, "image/png": {}}},
        **{code: {"model": ErrorResponse} for code in (401, 404, 422)},
    },
)
async def get_cover(
    book_id: UUID,
    user: CurrentUser,
    service: Covers,
    size: Literal["thumbnail", "full"] = "thumbnail",
) -> Response:
    data, mime = await service.get(user.id, book_id, size)
    return Response(
        data, media_type=mime, headers={"Cache-Control": "private, no-store"}
    )
