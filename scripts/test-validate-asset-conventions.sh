#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
validator="$repo_root/scripts/validate-asset-conventions.sh"
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT

valid_asset="$temp_dir/fideslayer-mark.svg"
invalid_asset="$temp_dir/FidesLayer Mark.svg"
touch "$valid_asset" "$invalid_asset"

"$validator" "$valid_asset"

if "$validator" "$invalid_asset"; then
  printf 'expected validator to reject an invalid asset filename\n' >&2
  exit 1
fi
