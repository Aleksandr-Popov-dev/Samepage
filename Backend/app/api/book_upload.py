from collections.abc import Awaitable, Callable

from fastapi import HTTPException, Request, Response
from fastapi.routing import APIRoute
from starlette.types import Message


class BookUploadRoute(APIRoute):
    def get_route_handler(self) -> Callable[[Request], Awaitable[Response]]:
        handler = super().get_route_handler()
        if "POST" not in self.methods:
            return handler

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
