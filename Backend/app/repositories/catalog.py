from sqlalchemy import func, select

from app.models import CatalogBook
from app.repositories.library import LibraryRepository


class CatalogRepository(LibraryRepository):
    async def lock_edition(self, key: str) -> CatalogBook | None:
        await self.session.execute(
            select(func.pg_advisory_xact_lock(int(key[:15], 16)))
        )
        return await self.session.scalar(
            select(CatalogBook).where(CatalogBook.dedup_key == key).with_for_update()
        )

    async def publish(self, publication: CatalogBook) -> None:
        self.session.add(publication)
        await self.session.flush()
