#!/usr/bin/env python3
"""Validate <!-- aethernative ... --> JSON metadata block in release notes files."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

BLOCK_RE = re.compile(r"<!--\s*aethernative\s*\n(.*?)\n\s*-->", re.DOTALL)
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def fail(message: str) -> int:
    print(f"FAIL: {message}", file=sys.stderr)
    return 1


def is_bilingual_text(value: object) -> bool:
    if isinstance(value, str):
        return bool(value.strip())
    if isinstance(value, dict):
        zh = value.get("zh")
        en = value.get("en")
        extra_keys = set(value.keys()) - {"zh", "en"}
        return (
            not extra_keys
            and isinstance(zh, str)
            and bool(zh.strip())
            and isinstance(en, str)
            and bool(en.strip())
        )
    return False


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: verify_release_notes_block.py <release_notes_markdown>", file=sys.stderr)
        return 2

    notes_path = Path(sys.argv[1])
    if not notes_path.is_file():
        return fail(f"Release notes file not found: {notes_path}")

    raw_text = notes_path.read_text(encoding="utf-8")
    match = BLOCK_RE.search(raw_text)
    if not match:
        return fail("Missing <!-- aethernative ... --> JSON metadata block")

    try:
        block = json.loads(match.group(1))
    except json.JSONDecodeError as exc:
        return fail(f"Invalid JSON inside <!-- aethernative --> block: {exc}")

    if not isinstance(block, dict):
        return fail("<!-- aethernative --> block must be a JSON object")

    for field in ("version", "build", "releasedAt", "sha256"):
        val = block.get(field)
        if not isinstance(val, str) or not val.strip():
            return fail(f"Missing or empty required string field '{field}'")

    if not DATE_RE.match(block["releasedAt"]):
        return fail(f"Field 'releasedAt' must use YYYY-MM-DD format, got '{block['releasedAt']}'")

    if not SHA256_RE.match(block["sha256"]):
        return fail(f"Field 'sha256' must be 64 lowercase hex characters, got '{block['sha256']}'")

    if "highlights" in block:
        return fail(
            "Deprecated key 'highlights' is forbidden: aethernative-site ignores 'highlights' and only emits Sparkle appcast sections from 'notes'"
        )

    summary = block.get("summary")
    if not isinstance(summary, dict) or not is_bilingual_text(summary):
        return fail("Field 'summary' must be a strict bilingual object { zh, en } with non-empty strings")

    notes = block.get("notes")
    if not isinstance(notes, list) or len(notes) == 0:
        return fail("Field 'notes' must be a non-empty array of categorized sections ({ title, items })")

    total_items = 0
    for idx, section in enumerate(notes):
        if not isinstance(section, dict):
            return fail(f"notes[{idx}] must be an object with 'title' and 'items'")
        title = section.get("title")
        if not isinstance(title, dict) or not is_bilingual_text(title):
            return fail(f"notes[{idx}].title must be a strict bilingual object {{ zh, en }}")
        items = section.get("items")
        if not isinstance(items, list) or len(items) == 0:
            return fail(f"notes[{idx}].items must be a non-empty array")
        for item_idx, item in enumerate(items):
            if not isinstance(item, dict) or not is_bilingual_text(item):
                return fail(f"notes[{idx}].items[{item_idx}] must be a strict bilingual object {{ zh, en }}")
            total_items += 1

    if total_items < 2:
        return fail(f"Release notes must contain at least 2 detailed items across sections (got {total_items})")

    print(
        f"PASS: verified aethernative release notes block "
        f"(version={block['version']}, build={block['build']}, sections={len(notes)}, items={total_items})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
