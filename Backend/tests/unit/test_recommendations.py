from unittest.mock import AsyncMock, MagicMock
from uuid import uuid4

import pytest

from app.domain.errors import DomainError, ErrorCode, RecommendationForbidden
from app.models import User
from app.schemas.recommendations import LibrarySource
from app.services.recommendations import RecommendationService


async def test_friendship_precedes_library_access() -> None:
    service = RecommendationService(MagicMock(), MagicMock())
    service.friends.lock_pair = AsyncMock(return_value=None)
    service.library.entry_for_update = AsyncMock()
    with pytest.raises(RecommendationForbidden):
        await service.send(User(id=uuid4()), LibrarySource(receiver_id=uuid4(), book_id=uuid4()))
    service.library.entry_for_update.assert_not_awaited()


async def test_handled_recommendation_cannot_be_rejected() -> None:
    service = RecommendationService(MagicMock(), MagicMock())
    service.library.lock_owner = AsyncMock()
    row = MagicMock(status="reading")
    service.repo.received = AsyncMock(return_value=(row, MagicMock(), MagicMock()))
    with pytest.raises(DomainError) as caught:
        await service.reject(User(id=uuid4()), uuid4())
    assert caught.value.code == ErrorCode.RECOMMENDATION_ALREADY_HANDLED
    assert row.status == "reading"
