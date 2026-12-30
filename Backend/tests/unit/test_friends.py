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
