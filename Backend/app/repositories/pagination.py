from typing import Any

from sqlalchemy import Select
from sqlalchemy.sql import SQLColumnExpression


def page_query[RowT: tuple[Any, ...]](
    query: Select[RowT],
    sort_by: SQLColumnExpression[Any],
    row_id: SQLColumnExpression[Any],
    *,
    limit: int,
    offset: int,
) -> Select[RowT]:
    return query.order_by(sort_by, row_id.asc()).limit(limit).offset(offset)
