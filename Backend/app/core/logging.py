import logging


def _hide_exception(record: logging.LogRecord) -> bool:
    # Uvicorn повторно логирует исключение даже после ответа обработчика 500.
    if record.exc_info:
        record.msg = "Ошибка ASGI (%s)"
        record.args = (type(record.exc_info[1]).__name__,)
        record.exc_info = None
        record.exc_text = None
    return True


def configure_logging() -> None:
    # Журнал доступа включает строку запроса целиком.
    logging.getLogger("uvicorn.access").disabled = True
    logging.getLogger("uvicorn.error").addFilter(_hide_exception)
