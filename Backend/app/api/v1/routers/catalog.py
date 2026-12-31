from typing import Annotated

from fastapi import APIRouter, Query

from app.api.dependencies.auth import CurrentUser
from app.api.dependencies.catalog import Catalog
from app.schemas.catalog import CatalogItem, CatalogQuery
from app.schemas.common import Page

router = APIRouter(prefix="/catalog", tags=["catalog"])


@router.get("/books")
async def search(
    query: Annotated[CatalogQuery, Query()], user: CurrentUser, service: Catalog
) -> Page[CatalogItem]:
    return await service.search(user.id, query)
