from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query, Response

from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.catalog import Catalog
from app.schemas.catalog import CatalogFeeds, CatalogItem, CatalogQuery
from app.schemas.common import Page
from app.schemas.library import AddFromLibrary, LibraryItem

router = APIRouter(prefix="/catalog", tags=["catalog"])


@router.get("/books")
async def search(
    query: Annotated[CatalogQuery, Query()], user: CurrentUser, service: Catalog
) -> Page[CatalogItem]:
    return await service.search(user.id, query)


@router.get("/feeds")
async def feeds(user: CurrentUser, service: Catalog) -> CatalogFeeds:
    return await service.feeds(user.id)


@router.post("/books/{book_id}/library", responses={201: {"model": LibraryItem}})
async def add(
    book_id: UUID,
    body: AddFromLibrary,
    user: CurrentUser,
    service: Catalog,
    response: Response,
) -> LibraryItem:
    item, created = await service.add(user.id, book_id, body)
    response.status_code = 201 if created else 200
    return item
