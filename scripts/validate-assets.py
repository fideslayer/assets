#!/usr/bin/env python3
"""Validate the repository's tracked asset naming and SVG conventions."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path
from xml.parsers import expat

ASSET_ROOTS = ("brand", "exports", "icons", "illustrations", "logos", "social")
KEBAB_CASE = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
# One lowercase extension after a single dot, as scripts/validate-asset-conventions.sh requires.
FILENAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*\.[a-z0-9]+")
MAX_SVG_BYTES = 1_000_000


class DtdDeclared(Exception):
    """Raised by the parser when an SVG declares a DOCTYPE or an entity."""


def repo_root() -> Path:
    """Return the top folder of the current Git repository, whatever the current folder is."""
    out = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"], check=True, capture_output=True, text=True,
    ).stdout
    return Path(out.rstrip("\n"))


def tracked_assets(repo: Path) -> list[Path]:
    """Return the tracked asset files, as git lists them."""
    out = subprocess.run(
        ["git", "ls-files", "-z", "--", *ASSET_ROOTS],
        cwd=repo, check=True, capture_output=True,
    ).stdout
    return [Path(p.decode("utf-8", "surrogateescape")) for p in out.split(b"\0") if p]


def reject_dtd(*_args: object) -> None:
    raise DtdDeclared


def check_svg(path: Path) -> str | None:
    try:
        if path.stat().st_size > MAX_SVG_BYTES:
            return f"SVG is larger than {MAX_SVG_BYTES} bytes"
        data = path.read_bytes()
        if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
            return "SVG must be UTF-8"
        # Refuse DOCTYPE and entity declarations (the parser expands entities); the
        # parser's own handlers ignore the same text inside comments and CDATA.
        # Namespace mode rejects an unbound prefix, as the old ElementTree parse did.
        parser = expat.ParserCreate(namespace_separator=" ")
        parser.StartDoctypeDeclHandler = reject_dtd
        parser.EntityDeclHandler = reject_dtd
        parser.Parse(data, True)
    except DtdDeclared:
        return "SVG must not declare a DOCTYPE or entities"
    except (OSError, expat.ExpatError) as exc:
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
            errors.append(f"filename is not lowercase kebab-case with one extension after a single dot: {ascii(str(path))}")
        if (repo / path).is_symlink():
            errors.append(f"asset must not be a symlink: {ascii(str(path))}")
            continue
        if path.suffix == ".svg" and (error := check_svg(repo / path)):
            errors.append(f"{ascii(str(path))}: {error}")
    return errors


def main(repo: Path | None = None) -> int:
    try:
        errors = validate(repo or repo_root())
    except (OSError, subprocess.CalledProcessError) as exc:
        print(f"Asset validation could not list tracked files with git: {exc}", file=sys.stderr)
        return 1
    if errors:
        print("Asset validation failed:", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1

    print("Asset naming and SVG validation passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
