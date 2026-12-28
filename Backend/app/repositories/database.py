from sqlalchemy import Integer, cast, func, select
from sqlalchemy.ext.asyncio import AsyncSession


class DatabaseRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def server_version(self) -> int:
        version = cast(func.current_setting("server_version_num"), Integer)
        return (await self.session.execute(select(version))).scalar_one()
