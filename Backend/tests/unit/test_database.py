from unittest.mock import AsyncMock

import pytest

from app.repositories.database import DatabaseRepository
from app.services.database import check_database


@pytest.mark.parametrize("version", [160000, 160016])
async def test_postgres_16(version: int) -> None:
    repository = AsyncMock(spec=DatabaseRepository)
    repository.server_version.return_value = version
    await check_database(repository)
    repository.server_version.assert_awaited_once()


@pytest.mark.parametrize("version", [150017, 170000])
async def test_unsupported_version(version: int) -> None:
    repository = AsyncMock(spec=DatabaseRepository)
    repository.server_version.return_value = version
    with pytest.raises(RuntimeError, match="PostgreSQL 16"):
        await check_database(repository)
