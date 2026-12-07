#!/usr/bin/env python3
"""Validate the repository's checked-in asset naming and SVG conventions."""

from __future__ import annotations

import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ASSET_ROOTS = ("brand", "exports", "icons", "illustrations", "logos", "social")
KEBAB_CASE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*(?:\.[a-z0-9]+)?$")


def main() -> int:
    errors: list[str] = []

    for root_name in ASSET_ROOTS:
        root = Path(root_name)
        if not root.exists():
            errors.append(f"missing asset directory: {root}")
            continue

        for path in root.rglob("*"):
            if path.is_dir() or path.name == ".gitkeep":
                continue
            relative = path.relative_to(root)
            if any(not KEBAB_CASE.fullmatch(part) for part in relative.parts):
                errors.append(f"filename is not lowercase kebab-case: {path}")
            if path.suffix.lower() == ".svg":
                try:
                    ET.parse(path)
                except ET.ParseError as exc:
                    errors.append(f"invalid SVG XML in {path}: {exc}")

    if errors:
        print("Asset validation failed:", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1

    print("Asset naming and SVG validation passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
