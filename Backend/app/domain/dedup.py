"""Immutable v1 encoding, also used by migration 0003."""

import hashlib
import json
import unicodedata
from collections.abc import Iterable


def _digest(value: object) -> str:
    data = json.dumps(value, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(data.encode("utf-8")).hexdigest()


def _normalize(value: str) -> str:
    return unicodedata.normalize("NFC", value.replace("\r\n", "\n").replace("\r", "\n"))


def content_hash(chapters: Iterable[tuple[str, str]]) -> str:
    return _digest([[_normalize(title), _normalize(text)] for title, text in chapters])


def make_dedup_key(title: str, author: str, digest: str) -> str:
    return _digest([title.strip().lower(), author.strip().lower(), digest])
