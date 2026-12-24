"""Reject PEM private keys embedded in release binaries as well as loose files."""
from pathlib import Path
import re
import sys

PEM = re.compile(
    rb"-----BEGIN (?:[A-Z0-9-]+ )*PRIVATE KEY-----\s+"
    rb"(?:Proc-Type:[^\n]+\s+DEK-Info:[^\n]+\s+)?[A-Za-z0-9+/]{32}"
)


def verify(root):
    if not root.exists():
        raise SystemExit(f"Missing audit target: {root.name}")
    for path in root.rglob("*") if root.is_dir() else [root]:
        if path.is_file() and not path.is_symlink() and PEM.search(path.read_bytes()):
            raise SystemExit(f"Embedded private key detected in {path.name}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("Expected an app bundle or binary")
    for target in sys.argv[1:]:
        verify(Path(target))
