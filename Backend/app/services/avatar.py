from pathlib import Path
from uuid import uuid4


class AvatarFile:
    def __init__(self, root: Path, path: str) -> None:
        self.target = root / path
        self.backup = root / uuid4().hex
        self.staging = root / uuid4().hex

    def install(self, data: bytes) -> None:
        self.target.parent.mkdir(parents=True, exist_ok=True)
        try:
            self.staging.write_bytes(data)
            if self.target.exists():
                self.backup.hardlink_to(self.target)
            self.staging.replace(self.target)
        except OSError:
            self.backup.unlink(missing_ok=True)
            raise
        finally:
            self.staging.unlink(missing_ok=True)

    def rollback(self) -> None:
        if self.backup.exists():
            self.backup.replace(self.target)
        else:
            self.target.unlink(missing_ok=True)
