#!/usr/bin/env python3
"""Validate the repository's tracked asset naming and SVG conventions."""

from __future__ import annotations

import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ASSET_ROOTS = ("brand", "exports", "icons", "illustrations", "logos", "social")
KEBAB_CASE = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
# One lowercase extension after a single dot, as scripts/validate-asset-conventions.sh requires.
FILENAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*\.[a-z0-9]+")


def tracked_assets(repo: Path) -> list[Path]:
    """Return the tracked asset files, as git lists them."""
    out = subprocess.run(
        ["git", "ls-files", "-z", "--", *ASSET_ROOTS],
        cwd=repo, check=True, capture_output=True,
    ).stdout
    return [Path(p.decode("utf-8", "surrogateescape")) for p in out.split(b"\0") if p]


def check_svg(path: Path) -> str | None:
    try:
        data = path.read_bytes()
        if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
            return "SVG must be UTF-8"
        # The standard-library parser expands entities, so refuse them outright.
        if b"<!DOCTYPE" in data or b"<!ENTITY" in data:
            return "SVG must not declare a DOCTYPE or entities"
        ET.fromstring(data)
    except (OSError, ET.ParseError) as exc:
        return f"cannot read SVG XML: {exc}"
    return None


def validate(repo: Path) -> list[str]:
    errors: list[str] = []
    for path in tracked_assets(repo):
        if path.name == ".gitkeep":
            continue
        if len(path.parts) < 2:
            errors.append(f"asset root must be a directory: {ascii(str(path))}")
            continue
        *parents, name = path.parts[1:]
        # ascii() escapes control characters so a hostile filename cannot forge log lines.
        if not all(KEBAB_CASE.fullmatch(part) for part in parents) or not FILENAME.fullmatch(name):
            errors.append(f"filename is not lowercase kebab-case with one extension: {ascii(str(path))}")
        if path.suffix == ".svg" and (error := check_svg(repo / path)):
            errors.append(f"{ascii(str(path))}: {error}")
    return errors


def main(repo: Path = Path()) -> int:
    errors = validate(repo)
    if errors:
        print("Asset validation failed:", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1

    print("Asset naming and SVG validation passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
