from app.repositories.database import DatabaseRepository


async def check_database(repository: DatabaseRepository) -> None:
    version = await repository.server_version()
    if version // 10_000 != 16:
        raise RuntimeError("Для запуска требуется PostgreSQL 16")
