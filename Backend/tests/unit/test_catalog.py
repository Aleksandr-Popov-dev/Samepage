from pathlib import Path
from unittest.mock import MagicMock
from xml.etree import ElementTree

from app.domain.epub import chapter
from app.schemas.catalog import Publication
from app.services.catalog import CatalogService


def test_chapter() -> None:
    root = ElementTree.fromstring(
        "<html><body><h1>Глава 1</h1><p>Этот <b>текст</b> здесь.</p>"
        "<nav>Меню</nav><div hidden=''>Скрыто</div><p>Конец</p></body></html>"
    )
    assert chapter(root, 1) == dict(
        id=1, title="Глава 1", text="Этот текст здесь.\nКонец"
    )


async def test_unconfirmed(tmp_path: Path) -> None:
    repo = MagicMock()
    source = Publication.model_validate(
        dict(
            file="example.epub",
            title="Тест",
            authors=[{"name": "Автор"}],
            translator=None,
            publication_year=None,
            edition="Первая",
            source_url="https://example.org",
            rights=dict(
                confirmed=False,
                text="Проверяется",
                translation="Нет",
                illustrations="Нет",
                attribution="Автор",
            ),
        )
    )
    assert await CatalogService(repo, tmp_path).import_one(tmp_path, source) == "rights_missing"
    repo.session.begin.assert_not_called()


async def test_empty_search(tmp_path: Path) -> None:
    from unittest.mock import AsyncMock, MagicMock
    from uuid import uuid4

    from app.schemas.catalog import CatalogQuery
    from app.services.catalog import CatalogService

    repo = MagicMock()
    repo.search = AsyncMock(return_value=([], 0))
    result = await CatalogService(repo, tmp_path).search(uuid4(), CatalogQuery(q=" ЁЖ "))
    repo.search.assert_awaited_once_with("еж", 20, 0)
    assert result.items == []


def test_author_groups() -> None:
    assert CatalogService.author_groups("  ", []) == []
    assert CatalogService.author_groups(" А Б ", None) == [{"а б"}]
    assert CatalogService.author_groups("", [
        {"name": "А", "aliases": ["П"]}, {"name": "Б"}
    ]) == [{"а", "п"}, {"б"}]


async def test_unavailable_catalog_book(tmp_path: Path) -> None:
    from unittest.mock import AsyncMock
    from uuid import uuid4

    import pytest

    from app.domain.errors import DomainError
    from app.schemas.library import AddFromLibrary

    repo = MagicMock()
    repo.lock_owner = AsyncMock()
    repo.publication = AsyncMock(return_value=None)
    with pytest.raises(DomainError):
        await CatalogService(repo, tmp_path).add(
            uuid4(), uuid4(), AddFromLibrary(status="reading")
        )
    repo.find_entry.assert_not_called()


async def test_description_access() -> None:
    from uuid import uuid4

    from app.models import Book
    from app.services.library import LibraryService

    service = LibraryService(MagicMock())
    book = Book(id=uuid4(), title="Книга", author="", language="ru", description="Текст")
    assert (await service.summary(book)).description is None
    assert (await service.summary(book, owns=True)).description == "Текст"
