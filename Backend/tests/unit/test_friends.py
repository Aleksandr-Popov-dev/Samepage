from unittest.mock import AsyncMock, MagicMock
from uuid import uuid4

import pytest

from app.domain.errors import DomainError, ErrorCode
from app.models import FriendRequest, User
from app.services.friends import FriendsService


@pytest.mark.parametrize("status,code", [
    ("accepted", ErrorCode.ALREADY_FRIENDS),
    ("pending", ErrorCode.REQUEST_ALREADY_SENT),
])
async def test_send_conflict(status: str, code: ErrorCode) -> None:
    user, peer = User(id=uuid4()), User(id=uuid4())
    repo, auth = MagicMock(), MagicMock()
    auth.repository.by_username = AsyncMock(return_value=peer)
    repo.lock_pair = AsyncMock(return_value=FriendRequest(
        sender_id=user.id, receiver_id=peer.id, status=status
    ))
    with pytest.raises(DomainError) as error:
        await FriendsService(repo, auth).send(user, "reader")
    assert error.value.code == code


async def test_empty_friend_page_retains_total() -> None:
    repo = MagicMock()
    repo.profiles = AsyncMock(return_value=(4, []))
    page = await FriendsService(repo, MagicMock()).friends(User(id=uuid4()), 10, 4)
    assert page.total == 4 and page.items == [] and page.offset == 4


async def test_search_hides_private_reading() -> None:
    from app.models import Book, UserBook
    from app.schemas.auth import UserPublic

    repo, auth = MagicMock(), MagicMock()
    auth.public_profile.return_value = UserPublic(
        id=uuid4(), username="reader", full_name="", avatar_url=None
    )
    repo.profiles = AsyncMock(return_value=(1, [
        (User(), "incoming", UserBook(), Book())
    ]))
    page = await FriendsService(repo, auth).profiles(User(id=uuid4()), 10, 0, "rea")
    assert page.items[0].current_book is None


@pytest.mark.parametrize("status", ["pending", "rejected"])
async def test_remove_keeps_non_friend_request(status: str) -> None:
    repo = MagicMock()
    repo.lock_pair = AsyncMock(return_value=FriendRequest(status=status))
    with pytest.raises(DomainError) as error:
        await FriendsService(repo, MagicMock()).remove(User(id=uuid4()), uuid4())
    assert error.value.code == ErrorCode.NOT_FRIENDS
    repo.remove.assert_not_called()
