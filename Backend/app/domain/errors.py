from enum import StrEnum


class ErrorCode(StrEnum):
    COVER_TOO_LARGE = "cover_too_large"
    COVER_EXISTS = "cover_exists"
    VALIDATION_ERROR = "validation_error"
    RECOMMENDATION_NOT_FOUND = "recommendation_not_found"
    RECOMMENDATION_ALREADY_HANDLED = "recommendation_already_handled"
    RECOMMENDATION_ALREADY_PENDING = "recommendation_already_pending"
    NOT_FRIENDS = "not_friends"
    SELF_FRIEND_REQUEST = "self_friend_request"
    USER_NOT_FOUND = "user_not_found"
    REQUEST_ALREADY_SENT = "request_already_sent"
    ALREADY_FRIENDS = "already_friends"
    FRIEND_REQUEST_NOT_FOUND = "friend_request_not_found"
    FRIEND_REQUEST_ALREADY_HANDLED = "friend_request_already_handled"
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


class RecommendationForbidden(DomainError):
    def __init__(self) -> None:
        super().__init__(ErrorCode.NOT_FRIENDS)
