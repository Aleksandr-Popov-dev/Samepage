import posixpath
from io import BytesIO
from pathlib import Path
from urllib.parse import unquote, urlsplit
from xml.etree import ElementTree as ET
from zipfile import ZipFile

from PIL import Image, ImageOps

from app.domain.errors import DomainError, ErrorCode

MAX_BYTES = 5 * 1024**2


def embedded_cover(path: Path) -> bytes | None:
    with ZipFile(path) as archive:

        def xml(name: str) -> ET.Element:
            if archive.getinfo(name).file_size > MAX_BYTES:
                raise ValueError("Invalid metadata")
            data = archive.read(name)
            if b"<!ENTITY" in data:
                raise ValueError("Unsupported XML")
            return ET.fromstring(data)

        container = xml("META-INF/container.xml")
        package = container.findall("{*}rootfiles/{*}rootfile")[0].attrib["full-path"]
        opf = xml(package)
        cover = opf.find("{*}metadata/{*}meta[@name='cover']")
        legacy = cover.get("content") if cover is not None else None
        items = opf.findall("{*}manifest/{*}item")
        for item in items:
            if "cover-image" not in item.get("properties", "").split() and not (
                legacy and item.get("id") == legacy
            ):
                continue
            href = urlsplit(item.attrib["href"])
            name = posixpath.normpath(
                posixpath.join(posixpath.dirname(package), unquote(href.path))
            )
            if href.scheme or href.netloc or name.startswith(("/", "../")):
                continue
            if archive.getinfo(name).file_size <= MAX_BYTES:
                return archive.read(name)
    return None


def thumbnail(data: bytes) -> tuple[str, bytes]:
    if len(data) > MAX_BYTES:
        raise DomainError(ErrorCode.COVER_TOO_LARGE)
    try:
        with Image.open(BytesIO(data), formats=("JPEG", "PNG")) as probe:
            if probe.width * probe.height > Image.MAX_IMAGE_PIXELS:
                raise ValueError("Too many pixels")
            probe.verify()
        with Image.open(BytesIO(data), formats=("JPEG", "PNG")) as original:
            fmt = original.format
            original.load()
            image = ImageOps.exif_transpose(original)
            if fmt == "JPEG":
                image = image.convert("RGB")
            else:
                image = image.convert("RGBA")
            image.thumbnail((320, image.height), Image.Resampling.LANCZOS)
            image.info.clear()
            out = BytesIO()
            image.save(out, format=fmt)
            return ("image/jpeg" if fmt == "JPEG" else "image/png"), out.getvalue()
    except (
        OSError,
        ValueError,
        SyntaxError,
        Image.DecompressionBombError,
        OverflowError,
    ):
        raise DomainError(ErrorCode.VALIDATION_ERROR) from None
