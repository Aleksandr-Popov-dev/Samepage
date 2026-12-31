from typing import Annotated

from fastapi import Depends, Request

from app.api.dependencies.session import Session
from app.repositories.library import LibraryRepository
from app.services.library import LibraryService


async def get_library_service(request: Request, session: Session) -> LibraryService:
    return LibraryService(LibraryRepository(session), request.app.state.settings.media_root)


Library = Annotated[LibraryService, Depends(get_library_service)]
