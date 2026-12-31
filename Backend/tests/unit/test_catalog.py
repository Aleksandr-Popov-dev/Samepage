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
