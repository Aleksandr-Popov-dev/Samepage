"""Read the linear XHTML spine of an owner-selected EPUB without extracting files."""

import posixpath
from pathlib import Path
from urllib.parse import unquote, urlsplit
from xml.etree import ElementTree as ET
from zipfile import ZipFile

BLOCKS = set("p div section article li br blockquote pre hr tr td dt dd".split())
SKIP = set("script style svg nav noscript template".split())
HEADINGS = set("h1 h2 h3 h4 h5 h6".split())


def chapter(root: ET.Element, number: int) -> dict[str, str | int] | None:
    body = root.find("{*}body")
    if body is None:
        raise ValueError("Missing body")
    lines: list[str] = []
    line: list[str] = []
    heading = ""

    def flush() -> None:
        text = " ".join("".join(line).split())
        if text:
            lines.append(text)
        line.clear()

    def visit(node: ET.Element) -> None:
        nonlocal heading
        tag = node.tag.split("}")[-1].lower()
        if tag in SKIP or "hidden" in node.attrib:
            return
        block = tag in BLOCKS or tag in HEADINGS
        if block:
            flush()
        if tag in HEADINGS and not lines and not heading:
            heading = " ".join("".join(node.itertext()).split())
            return
        line.append(node.text or "")
        for child in node:
            visit(child)
            line.append(child.tail or "")
        if block:
            flush()

    visit(body)
    flush()
    title = heading or " ".join(root.findtext("{*}head/{*}title", "").split())
    if not lines:
        return None
    if len(lines) > 1 and lines[0] == title:
        lines.pop(0)
    return {"id": number, "title": title or f"Глава {number}", "text": "\n".join(lines)}


def read_epub(path: Path) -> tuple[list[dict[str, str | int]], str | None]:
    with ZipFile(path) as archive:
        remaining = 200 * 1024**2
        if sum(f.file_size for f in archive.infolist()) > remaining:
            raise ValueError("Oversize EPUB")
        if archive.read("mimetype").strip() != b"application/epub+zip":
            raise ValueError("Invalid EPUB")
        if {"META-INF/license.lcpl", "META-INF/encryption.xml"}.intersection(
            archive.namelist()
        ):
            raise ValueError("Protected EPUB")

        def xml(name: str) -> ET.Element:
            nonlocal remaining
            data = archive.read(name)
            remaining -= len(data)
            if remaining < 0 or b"<!ENTITY" in data:
                raise ValueError("Unsupported XML")
            return ET.fromstring(data)

        container = xml("META-INF/container.xml")
        package = container.findall("{*}rootfiles/{*}rootfile")[0].attrib["full-path"]
        opf = xml(package)
        items = {e.attrib["id"]: e for e in opf.findall("{*}manifest/{*}item")}
        chapters = []
        for ref in opf.findall("{*}spine/{*}itemref"):
            if ref.get("linear") == "no":
                continue
            item = items[ref.attrib["idref"]]
            if item.get("media-type") not in {"application/xhtml+xml", "text/html"}:
                continue
            href = urlsplit(item.attrib["href"])
            name = posixpath.normpath(
                posixpath.join(posixpath.dirname(package), unquote(href.path))
            )
            if href.scheme or href.netloc or name.startswith(("/", "../")):
                raise ValueError("Invalid path")
            parsed = chapter(xml(name), len(chapters) + 1)
            if parsed:
                chapters.append(parsed)
        if not chapters or archive.testzip() is not None:
            raise ValueError("Empty or damaged EPUB")
        description = next(
            (value for node in opf.findall("{*}metadata/{*}description")
             if (value := "".join(node.itertext()).strip())),
            None,
        )
        return chapters, description
