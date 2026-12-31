import logging

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException

from app.domain.errors import (
    DomainError,
    ErrorCode,
    LibraryBookNotFound,
    RecommendationForbidden,
)
from app.schemas.common import ErrorDetail, ErrorResponse

logger = logging.getLogger(__name__)

DOMAIN_ERRORS = {
    ErrorCode.COVER_TOO_LARGE: (413, "Обложка слишком большая"),
    ErrorCode.COVER_EXISTS: (409, "Обложка уже существует"),
    ErrorCode.VALIDATION_ERROR: (422, "Некорректные данные запроса"),
    ErrorCode.RECOMMENDATION_NOT_FOUND: (404, "Рекомендация не найдена"),
    ErrorCode.RECOMMENDATION_ALREADY_HANDLED: (409, "Рекомендация уже обработана"),
    ErrorCode.RECOMMENDATION_ALREADY_PENDING: (
        409, "Вы уже порекомендовали эту книгу, друг ещё не ответил"
    ),
    ErrorCode.NOT_FRIENDS: (404, "Пользователь не в друзьях"),
    ErrorCode.SELF_FRIEND_REQUEST: (400, "Нельзя отправить запрос самому себе"),
    ErrorCode.USER_NOT_FOUND: (404, "Пользователь не найден"),
    ErrorCode.REQUEST_ALREADY_SENT: (409, "Запрос уже отправлен"),
    ErrorCode.ALREADY_FRIENDS: (409, "Вы уже друзья"),
    ErrorCode.FRIEND_REQUEST_NOT_FOUND: (404, "Запрос не найден"),
    ErrorCode.FRIEND_REQUEST_ALREADY_HANDLED: (409, "Запрос уже обработан"),
    ErrorCode.AVATAR_TOO_LARGE: (422, "Файл больше 5 МБ"),
    ErrorCode.UNSUPPORTED_AVATAR_FORMAT: (422, "Поддерживаются JPEG, PNG и HEIC"),
    ErrorCode.NO_CURRENT_BOOK: (404, "Нет книги, которую вы сейчас читаете"),
    ErrorCode.BOOK_NOT_FOUND: (404, "Книга не найдена"),
    ErrorCode.BOOK_ID_CONFLICT: (409, "Книга с таким идентификатором уже существует"),
    ErrorCode.NOT_AUTHENTICATED: (401, "Требуется вход"),
    ErrorCode.TOKEN_EXPIRED: (401, "Срок действия токена истёк"),
    ErrorCode.INVALID_TOKEN: (401, "Недействительный токен"),
    ErrorCode.INVALID_REFRESH_TOKEN: (401, "Сессия истекла, войдите снова"),
    ErrorCode.EMAIL_TAKEN: (409, "Этот email уже зарегистрирован"),
    ErrorCode.USERNAME_TAKEN: (409, "Этот username уже занят"),
    ErrorCode.INVALID_CREDENTIALS: (401, "Неверный логин или пароль"),
}

HTTP_ERRORS = {
    413: ("book_too_large", "Книга слишком большая"),
    401: ("not_authenticated", "Требуется вход"),
    404: ("not_found", "Адрес не найден"),
    405: ("method_not_allowed", "Метод не поддерживается"),
    422: ("validation_error", "Некорректные данные запроса"),
    500: ("internal_error", "Внутренняя ошибка сервера"),
}


def error_response(
    status: int, code: str, message: str, headers: dict[str, str] | None = None
) -> JSONResponse:
    if status == 401:
        headers = {**(headers or {}), "WWW-Authenticate": "Bearer"}
    body = ErrorResponse(error=ErrorDetail(code=code, message=message))
    return JSONResponse(body.model_dump(), status_code=status, headers=headers)


def register_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(DomainError)
    async def domain_error(request: Request, exc: DomainError) -> JSONResponse:
        status, message = DOMAIN_ERRORS[exc.code]
        if isinstance(exc, RecommendationForbidden):
            status, message = 403, "Рекомендовать можно только другу"
        if isinstance(exc, LibraryBookNotFound):
            message = "Книга не найдена в вашей библиотеке"
        return error_response(status, exc.code.value, message)

    @app.exception_handler(RequestValidationError)
    async def invalid_request(
        request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        return error_response(422, *HTTP_ERRORS[422])

    @app.exception_handler(HTTPException)
    async def http_error(request: Request, exc: HTTPException) -> JSONResponse:
        status = exc.status_code
        code, message = HTTP_ERRORS.get(
            status, ("http_error", "Ошибка запроса")
        )
        return error_response(status, code, message, exc.headers)

    @app.exception_handler(Exception)
    async def internal_error(request: Request, exc: Exception) -> JSONResponse:
        logger.error("Ошибка обработки запроса (%s)", type(exc).__name__)
        return error_response(500, *HTTP_ERRORS[500])
