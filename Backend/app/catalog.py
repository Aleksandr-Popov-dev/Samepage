"""Explicit, local batch command. Never run on application startup."""

import argparse
import asyncio
import json
import sys
from pathlib import Path

from pydantic import ValidationError
from sqlalchemy.ext.asyncio import async_sessionmaker

from app.core.config import Settings
from app.db.session import create_engine
from app.repositories.catalog import CatalogRepository
from app.schemas.catalog import Publication
from app.services.catalog import CatalogService


async def run(path: Path, settings: Settings) -> list[dict[str, str | int]]:
    items = json.loads(await asyncio.to_thread(path.read_text, encoding="utf-8"))
    if not isinstance(items, list):
        raise ValueError("Expected an array of publications")
    engine = create_engine(settings)
    sessions = async_sessionmaker(engine)
    report = []
    try:
        for index, item in enumerate(items, 1):
            name = ""
            try:
                source = Publication.model_validate(item)
                name = source.file
                async with sessions() as session:
                    service = CatalogService(CatalogRepository(session), settings.media_root)
                    result = await service.import_one(path.parent, source)
            except ValidationError:
                result = "invalid_metadata"
            except Exception as error:
                # Vendor exceptions can include the full document or query parameters.
                result = f"failed_{type(error).__name__}"
            report.append({"row": index, "file": name, "result": result})
    finally:
        await engine.dispose()
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("manifest", type=Path)
    report = asyncio.run(run(parser.parse_args().manifest, Settings()))
    json.dump(report, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")
    sys.exit(
        int(any(row["result"] not in {"published", "duplicate"} for row in report))
    )
