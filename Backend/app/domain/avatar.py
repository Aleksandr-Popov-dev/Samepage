from app.domain.errors import DomainError, ErrorCode

MAX_AVATAR_BYTES = 5 * 1024 * 1024


def avatar_extension(data: bytes) -> str:
    if len(data) > MAX_AVATAR_BYTES:
        raise DomainError(ErrorCode.AVATAR_TOO_LARGE)
    if (
        data.startswith(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR")
        and b"IDAT" in data and data.endswith(b"IEND\xaeB\x60\x82")
    ):
        return "png"
    if (
        data.startswith(b"\xff\xd8\xff")
        and b"\xff\xda" in data and b"\xff\xd9" in data
    ):
        return "jpg"
    size = int.from_bytes(data[:4])
    if data[4:8] == b"ftyp" and 16 <= size <= len(data) and size % 4 == 0:
        brands = {b"heic", b"heix", b"hevc", b"hevx"}
        if data[8:12] in brands or any(
            data[i:i + 4] in brands for i in range(16, size, 4)
        ):
            return "heic"
    raise DomainError(ErrorCode.UNSUPPORTED_AVATAR_FORMAT)
