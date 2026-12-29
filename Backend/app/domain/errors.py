from enum import StrEnum


class ErrorCode(StrEnum):
    AVATAR_TOO_LARGE = "avatar_too_large"
    UNSUPPORTED_AVATAR_FORMAT = "unsupported_avatar_format"
    NO_CURRENT_BOOK = "no_current_book"
    BOOK_NOT_FOUND = "book_not_found"
    BOOK_ID_CONFLICT = "book_id_conflict"
    NOT_AUTHENTICATED = "not_authenticated"
    TOKEN_EXPIRED = "token_expired"
    INVALID_TOKEN = "invalid_token"
    INVALID_REFRESH_TOKEN = "invalid_refresh_token"
    EMAIL_TAKEN = "email_taken"
    USERNAME_TAKEN = "username_taken"
    INVALID_CREDENTIALS = "invalid_credentials"


class DomainError(Exception):
    def __init__(self, code: ErrorCode) -> None:
        self.code = code
        super().__init__(code.value)


class LibraryBookNotFound(DomainError):
    def __init__(self) -> None:
        super().__init__(ErrorCode.BOOK_NOT_FOUND)
