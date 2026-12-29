from collections.abc import Awaitable, Callable
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from fastapi.routing import APIRoute
from starlette.types import Message

from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.session import Session
from app.repositories.library import LibraryRepository
from app.schemas.common import ErrorResponse
from app.schemas.library import LibraryUpload, UploadResult
from app.services.library import LibraryService


class BookUploadRoute(APIRoute):
    def get_route_handler(self) -> Callable[[Request], Awaitable[Response]]:
        handler = super().get_route_handler()

        async def limited(request: Request) -> Response:
            limit = request.app.state.settings.max_book_size_bytes
            length = request.headers.get("content-length")
            if length is not None:
                if not length.isascii() or not length.isdecimal():
                    raise HTTPException(422)
                digits = length.lstrip("0") or "0"
                if len(digits) > len(str(limit)) or int(digits) > limit:
                    raise HTTPException(413)
            remaining = limit

            async def receive() -> Message:
                nonlocal remaining
                message = await request.receive()
                remaining -= len(message.get("body", b""))
                if remaining < 0:
                    raise HTTPException(413)
                return message

            return await handler(Request(request.scope, receive))

        return limited


router = APIRouter(tags=["library"], route_class=BookUploadRoute)


async def get_library_service(session: Session) -> LibraryService:
    return LibraryService(LibraryRepository(session))


@router.post(
    "/me/library",
    status_code=201,
    responses={
        200: {"model": UploadResult},
        401: {"model": ErrorResponse},
        409: {"model": ErrorResponse},
        413: {"model": ErrorResponse},
        422: {"model": ErrorResponse},
    },
)
async def upload(
    body: LibraryUpload,
    response: Response,
    user: CurrentUser,
    service: Annotated[LibraryService, Depends(get_library_service)],
) -> UploadResult:
    result = await service.upload(user.id, body)
    if result.duplicate:
        response.status_code = 200
    return result
