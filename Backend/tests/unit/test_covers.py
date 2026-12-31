from io import BytesIO
from pathlib import Path
from zipfile import ZipFile

import pytest
from PIL import Image

from app.domain.covers import embedded_cover, thumbnail
from app.domain.errors import DomainError


@pytest.mark.parametrize("legacy", [True, False])
def test_embedded_cover(tmp_path: Path, png: bytes, legacy: bool) -> None:
    path = tmp_path / "edition.epub"
    meta = '<meta name="cover" content="picture"/>' if legacy else ""
    properties = "" if legacy else "nav cover-image"
    with ZipFile(path, "w") as archive:
        archive.writestr(
            "META-INF/container.xml",
            '<container><rootfiles><rootfile full-path="OPS/p.opf"/></rootfiles></container>',
        )
        archive.writestr(
            "OPS/p.opf",
            f"<package><metadata>{meta}</metadata><manifest>"
            f'<item id="picture" properties="{properties}" href="../a%20b.png"/>'
            "</manifest></package>",
        )
        archive.writestr("a b.png", png)
    assert embedded_cover(path) == png


@pytest.mark.parametrize("fmt", ["JPEG", "PNG"])
def test_thumbnail(fmt: str) -> None:
    data = BytesIO()
    Image.new("RGB", (640, 960)).save(data, format=fmt)
    mime, small = thumbnail(data.getvalue())
    assert mime == f"image/{fmt.lower()}"
    with Image.open(BytesIO(small)) as image:
        assert image.size == (320, 480) and image.format == fmt
    with pytest.raises(DomainError):
        thumbnail(data.getvalue()[:100])
