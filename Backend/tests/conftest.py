import pytest

from app.core.config import Settings


@pytest.fixture(scope="session")
def settings() -> Settings:
    return Settings().for_tests()
