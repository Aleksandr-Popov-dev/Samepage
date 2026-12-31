from typing import Annotated

from fastapi import Depends, Request

from app.api.dependencies.session import Session
from app.repositories.catalog import CatalogRepository
from app.services.catalog import CatalogService


async def get_catalog_service(request: Request, session: Session) -> CatalogService:
    return CatalogService(
        CatalogRepository(session), request.app.state.settings.media_root
    )


Catalog = Annotated[CatalogService, Depends(get_catalog_service)]
