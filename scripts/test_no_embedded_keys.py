"""Use synthetic bytes only. Never log the matched data."""
from pathlib import Path
import tempfile
from verify_no_embedded_keys import verify

with tempfile.TemporaryDirectory() as tmp:
    app = Path(tmp) / "Example.app"
    binary = app / "Contents/MacOS/example"
    binary.parent.mkdir(parents=True)
    header = b"-----BEGIN PRIVATE KEY-----"
    binary.write_bytes(header + b"\0" + b"A" * 64)
    verify(app)
    for kind in (b"", b"RSA ", b"OPENSSH ", b"EC ", b"ENCRYPTED "):
        binary.write_bytes(b"\0" + header.replace(b"PRIVATE", kind + b"PRIVATE") + b"\n" + b"A" * 64)
        try:
            verify(app)
        except SystemExit as error:
            assert str(error) == "Embedded private key detected in example"
        else:
            raise AssertionError("Key embedded in a binary was missed")
print("Embedded key scanner passed")
