DEDUP_SEPARATOR = "\u001f"


def make_dedup_key(title: str, author: str) -> str:
    return f"{title.strip().lower()}{DEDUP_SEPARATOR}{author.strip().lower()}"
