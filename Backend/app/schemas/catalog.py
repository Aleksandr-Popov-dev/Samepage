from typing import Annotated

from pydantic import Field, HttpUrl, StrictBool, StringConstraints

from app.schemas.common import ApiModel, Pagination
from app.schemas.library import BookSummary, LibraryItem

Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1)]


class Author(ApiModel):
    name: Text
    aliases: list[Text] = Field(default_factory=list)


class Rights(ApiModel):
    confirmed: StrictBool
    text: Text
    translation: Text
    illustrations: Text
    attribution: Text
    provider_cover: StrictBool = False
    embedded_cover: StrictBool = False


class Publication(ApiModel):
    file: Text
    cover_file: Text | None = None
    title: Text = Field(max_length=500)
    authors: list[Author] = Field(min_length=1)
    description: str | None = None
    translator: Text | None
    publication_year: int | None
    edition: Text
    source_url: HttpUrl
    rights: Rights


class CatalogQuery(Pagination):
    q: Text
    limit: int = Field(default=20, ge=1, le=100)


class CatalogItem(BookSummary):
    library_item: LibraryItem | None


class CatalogFeeds(ApiModel):
    favorite_authors: list[CatalogItem]
    friends_reading: list[CatalogItem]
