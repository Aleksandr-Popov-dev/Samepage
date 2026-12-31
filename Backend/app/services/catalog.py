import asyncio
from pathlib import Path
from uuid import uuid4

from app.domain.dedup import content_hash, make_dedup_key
from app.domain.epub import read_epub
from app.models import Book, BookContent, CatalogBook
from app.repositories.catalog import CatalogRepository
from app.schemas.catalog import Publication
from app.schemas.library import BookModel


class CatalogService:
    def __init__(self, repo: CatalogRepository) -> None:
        self.repo = repo

    async def import_one(self, root: Path, source: Publication) -> str:
        if not source.rights.confirmed:
            return "rights_missing"
        path = (root / source.file).resolve()
        if not path.is_relative_to(root.resolve()) or path.suffix.lower() != ".epub":
            raise ValueError("Invalid file")
        model = BookModel.model_validate(
            dict(
                id=uuid4(),
                title=source.title,
                author=", ".join(a.name for a in source.authors),
                language="ru",
                translator=source.translator,
                publication_year=source.publication_year,
                format_version=1,
                chapters=await asyncio.to_thread(read_epub, path),
            )
        )
        digest = content_hash((c.title, c.text) for c in model.chapters)
        key = make_dedup_key(model.title, model.author, digest)
        async with self.repo.session.begin():
            existing = await self.repo.lock_edition(key)
            if existing is not None:
                return "duplicate" if existing.is_published else "unpublished"
            cid = await self.repo.shared_content(
                BookContent(
                    content_hash=digest,
                    format_version=1,
                    chapters=[c.model_dump() for c in model.chapters],
                )
            )
            book = await self.repo.insert_book(
                Book(
                    id=model.id,
                    title=model.title,
                    author=model.author,
                    language=model.language,
                    translator=model.translator,
                    publication_year=model.publication_year,
                    chapter_count=len(model.chapters),
                    content_id=cid,
                )
            )
            if book is None:
                raise RuntimeError("ID conflict")
            await self.repo.publish(
                CatalogBook(
                    book_id=model.id,
                    source_url=str(source.source_url),
                    rights={**source.rights.model_dump(), "edition": source.edition},
                    authors=[a.model_dump() for a in source.authors],
                    is_published=True,
                    dedup_key=key,
                )
            )
            return "published"
