import pytest

from app.core.config import Settings


@pytest.fixture(scope="session")
def settings() -> Settings:
    return Settings().for_tests()


@pytest.fixture
def png() -> bytes:
    import struct
    import zlib

    def chunk(name: bytes, body: bytes) -> bytes:
        return struct.pack(">I", len(body)) + name + body + struct.pack(">I", zlib.crc32(name + body))

    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 640, 960, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress((b"\x00" + b"\xaa\x44\x55" * 640) * 960))
        + chunk(b"IEND", b"")
    )
