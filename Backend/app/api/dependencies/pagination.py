from typing import Annotated

from fastapi import Query

from app.schemas.common import Pagination

PageParams = Annotated[Pagination, Query()]
