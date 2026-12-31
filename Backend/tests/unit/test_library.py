from datetime import UTC, datetime
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.dedup import content_hash, make_dedup_key
from app.domain.errors import DomainError, ErrorCode
from app.models import Book, UserBook
from app.repositories.library import LibraryRepository
from app.schemas.library import (
    AddFromLibrary,
    LibraryQuery,
    LibraryUpload,
    MatchRequest,
    ProgressUpdate,
    StatusUpdate,
)
from app.services.library import LibraryService


@pytest.fixture
def repo() -> MagicMock:
    repository = MagicMock(spec=LibraryRepository)
    repository.session = MagicMock(spec=AsyncSession)
    repository.published.return_value = None
    repository.occupied.return_value = False
    repository.find_entry.return_value = None
    repository.insert_book.return_value = None
    return repository


@pytest.fixture
def body() -> LibraryUpload:
    return LibraryUpload(
        id=uuid4(),
        title="  МИР ",
        author=" Автор ",
        language="ru",
        format_version=1,
        chapters=[],
        status="finished",
        progress=0.25,
        updated_at=datetime.now(UTC),
    )


async def test_new_finished_book(repo: MagicMock, body: LibraryUpload) -> None:
    repo.insert_book.return_value = Book(
        id=body.id, title=body.title, author=body.author, language="ru"
    )
    repo.save.side_effect = lambda entry: setattr(entry, "created_at", datetime.now(UTC))
    result = await LibraryService(repo).upload(uuid4(), body)
    entry, = repo.save.await_args.args
    assert entry.dedup_key == make_dedup_key("мир", "автор", content_hash([]))
    assert repo.shared_content.await_args.args[0].content_hash == content_hash([])
    assert result.progress == 1 and not result.duplicate


async def test_conflict_without_recommendation(
    repo: MagicMock, body: LibraryUpload
) -> None:
    repo.occupied.return_value = True
    with pytest.raises(DomainError) as error:
        await LibraryService(repo).upload(uuid4(), body)
    assert error.value.code == ErrorCode.BOOK_ID_CONFLICT
    repo.save.assert_not_awaited()


async def test_duplicate_by_server_metadata(
    repo: MagicMock, body: LibraryUpload
) -> None:
    user_id = uuid4()
    original = Book(id=uuid4(), title="МИР", author="Автор", language="ru")
    entry = UserBook(created_at=datetime.now(UTC), status="reading", progress=0.3, updated_at=datetime.now(UTC))
    repo.find_entry.return_value = (original, entry)
    result = await LibraryService(repo).upload(user_id, body)
    repo.find_entry.assert_awaited_with(
        user_id, body.id, make_dedup_key("мир", "автор", content_hash([]))
    )
    assert result.duplicate and result.book_id == original.id and result.progress == 0.3
    repo.save.assert_not_awaited()


async def test_current_requires_reading_entry(repo: MagicMock) -> None:
    uid = uuid4()
    repo.latest_by_status.return_value = None
    with pytest.raises(DomainError) as error:
        await LibraryService(repo).current_book(uid)
    assert error.value.code == ErrorCode.NO_CURRENT_BOOK
    repo.latest_by_status.assert_awaited_once_with(uid, "reading")


async def test_missing_or_inaccessible_content(repo: MagicMock) -> None:
    uid, book_id = uuid4(), uuid4()
    repo.accessible_content.return_value = None
    with pytest.raises(DomainError) as error:
        await LibraryService(repo).book_content(uid, book_id)
    assert error.value.code == ErrorCode.BOOK_NOT_FOUND
    repo.accessible_content.assert_awaited_once_with(uid, book_id)


async def test_progress_locks_own_entry_and_finishes(repo: MagicMock) -> None:
    uid = uuid4()
    book = Book(id=uuid4(), title="Книга", author="", language="ru")
    body = ProgressUpdate(status="finished", progress=0.1, updated_at=datetime.now(UTC))
    repo.entry_for_update.return_value = (book, UserBook(created_at=datetime.now(UTC)))
    result = await LibraryService(repo).update_progress(uid, book.id, body)
    repo.entry_for_update.assert_awaited_once_with(uid, book.id)
    assert result.progress == 1 and result.status == "finished"
    assert result.updated_at == body.updated_at
    repo.entry_for_update.return_value = None
    with pytest.raises(DomainError) as error:
        await LibraryService(repo).update_progress(uid, book.id, body)
    assert error.value.code == ErrorCode.BOOK_NOT_FOUND


async def test_empty_library_page(repo: MagicMock) -> None:
    user_id = uuid4()
    repo.list_entries.return_value = [], 7
    query = LibraryQuery(status="reading", offset=10)
    page = await LibraryService(repo).list_entries(user_id, query)
    repo.list_entries.assert_awaited_once_with(user_id, "reading", 50, 10)
    assert page.items == [] and page.total == 7 and page.offset == 10


@pytest.mark.parametrize("old", ["reading", "finished", "postponed"])
@pytest.mark.parametrize("new", ["finished", "postponed"])
async def test_status_changes(repo: MagicMock, old: str, new: str) -> None:
    book = Book(id=uuid4(), title="A", author="", language="ru")
    entry = UserBook(created_at=datetime.now(UTC), status=old, progress=1 if old == "finished" else 0.3)
    repo.entry_for_update.return_value = book, entry
    before = datetime.now(UTC)
    result = await LibraryService(repo).update_status(
        uuid4(), book.id, StatusUpdate(status=new)
    )
    assert result.progress == (1 if new == "finished" else 0 if old == "finished" else 0.3)
    assert result.status == new and before <= result.updated_at <= datetime.now(UTC)


async def test_delete_requires_ownership(repo: MagicMock) -> None:
    owner, book = uuid4(), uuid4()
    service = LibraryService(repo)
    repo.remove_entry.return_value = False
    with pytest.raises(DomainError) as error:
        await service.delete_book(owner, book)
    assert error.value.code == ErrorCode.BOOK_NOT_FOUND
    repo.delete_unreferenced.assert_not_awaited()
    repo.remove_entry.return_value = True
    await service.delete_book(owner, book)
    repo.delete_unreferenced.assert_awaited_once_with(book)


async def test_other_library_excludes_self(repo: MagicMock) -> None:
    uid = uuid4()
    with pytest.raises(DomainError) as error:
        await LibraryService(repo).list_entries(uid, LibraryQuery(status="reading"), viewer=uid)
    assert error.value.code == ErrorCode.USER_NOT_FOUND
    repo.list_entries.assert_not_called()


async def test_missing_source_does_not_change_library(repo: MagicMock) -> None:
    repo.entry_for_update.return_value = None
    with pytest.raises(DomainError) as error:
        await LibraryService(repo).add_from_library(
            uuid4(), uuid4(), uuid4(), AddFromLibrary(status="reading")
        )
    assert error.value.code == ErrorCode.BOOK_NOT_FOUND
    repo.find_entry.assert_not_called()
    repo.save.assert_not_called()


def test_hash_vector() -> None:
    pairs = [("И\u0306/я", '"Текст"\r\nстрока\r\\\t'), ("Б", "ё")]
    assert content_hash(pairs) == "237b69116429c24a0af847d3e2a7078f007514f30051434877fd87ec64e8eabb"
    assert content_hash(pairs) == content_hash([("Й/я", '"Текст"\nстрока\n\\\t'), ("Б", "ё")])
    assert content_hash(pairs) != content_hash(reversed(pairs))


async def test_match_prefers_own(repo: MagicMock) -> None:
    own = uuid4()
    repo.own_ids.return_value = {make_dedup_key("A", "", "a" * 64): own}
    request = MatchRequest(title=" a ", author="", content_hash="a" * 64)
    assert (await LibraryService(repo).match(uuid4(), request)).book_id == own
    repo.published.assert_not_awaited()
