import pytest

from app.local import local_settings


@pytest.mark.parametrize("enabled,database", [("0", "samepage"), ("1", "samepage_test")])
def test_local_guard(monkeypatch: pytest.MonkeyPatch, enabled: str, database: str) -> None:
    monkeypatch.setenv("SAMEPAGE_LOCAL", enabled)
    monkeypatch.setenv("DATABASE_URL", f"postgresql://db/{database}")
    with pytest.raises(RuntimeError):
        local_settings()
