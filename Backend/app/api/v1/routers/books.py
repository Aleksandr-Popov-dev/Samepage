from uuid import UUID

from fastapi import APIRouter

from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.library import Library
from app.schemas.common import ErrorResponse
from app.schemas.library import BookContentResponse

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
