from typing import Annotated

from fastapi import Depends

from app.api.dependencies.session import Session
from app.repositories.library import LibraryRepository
from app.services.library import LibraryService


async def get_library_service(session: Session) -> LibraryService:
    return LibraryService(LibraryRepository(session))


Library = Annotated[LibraryService, Depends(get_library_service)]
