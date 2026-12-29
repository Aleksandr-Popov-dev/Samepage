from enum import StrEnum


class BookStatus(StrEnum):
    READING = "reading"
    FINISHED = "finished"
    POSTPONED = "postponed"
