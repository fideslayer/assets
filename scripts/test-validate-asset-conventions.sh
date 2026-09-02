#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
validator="$repo_root/scripts/validate-asset-conventions.sh"
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT

valid_asset="$temp_dir/fideslayer-mark.svg"
invalid_asset="$temp_dir/FidesLayer Mark.svg"
invalid_extension="$temp_dir/fideslayer-mark.SVG"
directory_asset="$temp_dir/fideslayer-directory.svg"
missing_asset="$temp_dir/fideslayer-missing.svg"
linked_asset="$temp_dir/fideslayer-linked.svg"
touch "$valid_asset" "$invalid_asset" "$invalid_extension"
mkdir "$directory_asset"
ln -s "$valid_asset" "$linked_asset"

"$validator" "$valid_asset"

for invalid_path in "$invalid_asset" "$invalid_extension" "$directory_asset" "$missing_asset" "$linked_asset"; do
  if "$validator" "$invalid_path"; then
    printf 'expected validator to reject an invalid asset filename: %s\n' "$invalid_path" >&2
    exit 1
  fi
done
