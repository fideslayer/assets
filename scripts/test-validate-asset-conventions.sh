#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
validator="$repo_root/scripts/validate-asset-conventions.sh"
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT

valid_asset="$temp_dir/fideslayer-mark.svg"
second_valid_asset="$temp_dir/fideslayer-wordmark.svg"
placeholder_asset="$temp_dir/.gitkeep"
invalid_asset="$temp_dir/FidesLayer Mark.svg"
invalid_extension="$temp_dir/fideslayer-mark.SVG"
directory_asset="$temp_dir/fideslayer-directory.svg"
missing_asset="$temp_dir/fideslayer-missing.svg"
linked_asset="$temp_dir/fideslayer-linked.svg"
hardlink_target="$temp_dir/fideslayer-hardlink-target.svg"
hardlinked_asset="$temp_dir/fideslayer-hardlinked.svg"
hardlinked_placeholder_directory="$temp_dir/placeholder-hardlink"
hardlinked_placeholder="$hardlinked_placeholder_directory/.gitkeep"
dash_prefixed_asset="$temp_dir/-fideslayer.svg"
touch "$valid_asset" "$placeholder_asset" "$invalid_asset" "$invalid_extension"
touch "$dash_prefixed_asset"
mkdir "$directory_asset"
ln -s "$valid_asset" "$linked_asset"

valid_output="$("$validator" "$valid_asset" "$placeholder_asset")"
if [ "$valid_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to ignore .gitkeep placeholders, got: %s\n' "$valid_output" >&2
  exit 1
fi

dash_prefixed_output="$(cd "$temp_dir" && "$validator" -- -fideslayer.svg 2>&1)" || dash_prefixed_status=$?
if [ "${dash_prefixed_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a dash-prefixed filename\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: -fideslayer.svg' <<<"$dash_prefixed_output"; then
  printf 'expected validator to report the dash-prefixed filename, got: %s\n' "$dash_prefixed_output" >&2
  exit 1
fi

delimiter_only_output="$("$validator" -- 2>&1)" || delimiter_only_status=$?
if [ "${delimiter_only_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a delimiter without asset paths\n' >&2
  exit 1
fi

if ! grep -Fq 'expected at least one asset path after --' <<<"$delimiter_only_output"; then
  printf 'expected validator to explain missing asset paths after a delimiter, got: %s\n' "$delimiter_only_output" >&2
  exit 1
fi

placeholder_only_output="$("$validator" "$placeholder_asset")"
if [ "$placeholder_only_output" != 'asset filename conventions passed (0 files checked)' ]; then
  printf 'expected validator to report zero checked files for only .gitkeep placeholders, got: %s\n' "$placeholder_only_output" >&2
  exit 1
fi

touch "$second_valid_asset"
plural_output="$("$validator" "$valid_asset" "$second_valid_asset")"
if [ "$plural_output" != 'asset filename conventions passed (2 files checked)' ]; then
  printf 'expected validator to use plural output for multiple assets, got: %s\n' "$plural_output" >&2
  exit 1
fi

gnu_stat_bin="$temp_dir/gnu-stat-bin"
mkdir "$gnu_stat_bin"
cat > "$gnu_stat_bin/stat" <<'EOF'
#!/usr/bin/env sh
case "$1" in
  -c)
    printf '1\n'
    ;;
  -f)
    printf '255\n'
    ;;
  *)
    exit 1
    ;;
esac
EOF
chmod +x "$gnu_stat_bin/stat"
gnu_stat_output="$(PATH="$gnu_stat_bin:$PATH" "$validator" "$valid_asset")"
if [ "$gnu_stat_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to prefer GNU stat link counts, got: %s\n' "$gnu_stat_output" >&2
  exit 1
fi

bsd_stat_bin="$temp_dir/bsd-stat-bin"
mkdir "$bsd_stat_bin"
cat > "$bsd_stat_bin/stat" <<'EOF'
#!/usr/bin/env sh
case "$1" in
  -c)
    exit 1
    ;;
  -f)
    printf '1\n'
    ;;
  *)
    exit 1
    ;;
esac
EOF
chmod +x "$bsd_stat_bin/stat"
bsd_stat_output="$(PATH="$bsd_stat_bin:$PATH" "$validator" "$valid_asset")"
if [ "$bsd_stat_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to fall back to BSD stat link counts, got: %s\n' "$bsd_stat_output" >&2
  exit 1
fi

bsd_hardlink_target="$temp_dir/fideslayer-bsd-hardlink-target.svg"
bsd_hardlinked_asset="$temp_dir/fideslayer-bsd-hardlinked.svg"
touch "$bsd_hardlink_target"
ln "$bsd_hardlink_target" "$bsd_hardlinked_asset"
bsd_hardlink_stat_bin="$temp_dir/bsd-hardlink-stat-bin"
mkdir "$bsd_hardlink_stat_bin"
cat > "$bsd_hardlink_stat_bin/stat" <<'EOF'
#!/usr/bin/env sh
case "$1" in
  -c)
    exit 1
    ;;
  -f)
    printf '2\n'
    ;;
  *)
    exit 1
    ;;
esac
EOF
chmod +x "$bsd_hardlink_stat_bin/stat"
bsd_hardlink_output="$(PATH="$bsd_hardlink_stat_bin:$PATH" "$validator" "$bsd_hardlinked_asset" 2>&1)" || bsd_hardlink_status=$?
if [ "${bsd_hardlink_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject hard links reported by BSD stat\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $bsd_hardlinked_asset (expected an unlinked regular file)" <<<"$bsd_hardlink_output"; then
  printf 'expected validator to reject BSD stat hard links, got: %s\n' "$bsd_hardlink_output" >&2
  exit 1
fi

unavailable_stat_bin="$temp_dir/unavailable-stat-bin"
mkdir "$unavailable_stat_bin"
cat > "$unavailable_stat_bin/stat" <<'EOF'
#!/usr/bin/env sh
exit 1
EOF
chmod +x "$unavailable_stat_bin/stat"
unavailable_stat_output="$(PATH="$unavailable_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || unavailable_stat_status=$?
if [ "${unavailable_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject unavailable link-count metadata\n' >&2
  exit 1
fi

if ! grep -Fq "unable to read link count: $valid_asset" <<<"$unavailable_stat_output"; then
  printf 'expected validator to explain unavailable link-count metadata, got: %s\n' "$unavailable_stat_output" >&2
  exit 1
fi

malformed_stat_bin="$temp_dir/malformed-stat-bin"
mkdir "$malformed_stat_bin"
cat > "$malformed_stat_bin/stat" <<'EOF'
#!/usr/bin/env sh
case "$1" in
  -c)
    printf 'not-a-number\n'
    ;;
  -f)
    exit 1
    ;;
  *)
    exit 1
    ;;
esac
EOF
chmod +x "$malformed_stat_bin/stat"
malformed_stat_output="$(PATH="$malformed_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || malformed_stat_status=$?
if [ "${malformed_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject malformed link-count metadata\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: not-a-number)" <<<"$malformed_stat_output"; then
  printf 'expected validator to report malformed link-count metadata, got: %s\n' "$malformed_stat_output" >&2
  exit 1
fi

malformed_gnu_stat_bin="$temp_dir/malformed-gnu-stat-bin"
mkdir "$malformed_gnu_stat_bin"
cat > "$malformed_gnu_stat_bin/stat" <<'EOF'
#!/usr/bin/env sh
case "$1" in
  -c)
    printf 'not-a-number\n'
    ;;
  -f)
    printf '1\n'
    ;;
  *)
    exit 1
    ;;
esac
EOF
chmod +x "$malformed_gnu_stat_bin/stat"
malformed_gnu_stat_output="$(PATH="$malformed_gnu_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || malformed_gnu_stat_status=$?
if [ "${malformed_gnu_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject malformed GNU link-count metadata without falling back to BSD stat\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: not-a-number)" <<<"$malformed_gnu_stat_output"; then
  printf 'expected validator to preserve malformed GNU link-count diagnostics, got: %s\n' "$malformed_gnu_stat_output" >&2
  exit 1
fi

touch "$hardlink_target"
ln "$hardlink_target" "$hardlinked_asset"
mkdir "$hardlinked_placeholder_directory"
ln "$hardlink_target" "$hardlinked_placeholder"

invalid_output="$("$validator" "$invalid_asset" "$invalid_extension" "$directory_asset" "$missing_asset" "$linked_asset" "$hardlinked_asset" "$hardlinked_placeholder" 2>&1)" || invalid_status=$?
if [ "${invalid_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject invalid asset paths\n' >&2
  exit 1
fi

invalid_paths=("$invalid_asset" "$invalid_extension" "$directory_asset" "$missing_asset" "$linked_asset" "$hardlinked_asset" "$hardlinked_placeholder")
invalid_messages=("invalid asset filename" "invalid asset filename" "invalid asset path" "invalid asset path" "invalid asset path" "invalid asset path" "invalid asset path")
for index in "${!invalid_paths[@]}"; do
  invalid_path="${invalid_paths[$index]}"
  invalid_message="${invalid_messages[$index]}"
  if ! grep -Fq "$invalid_message: $invalid_path" <<<"$invalid_output"; then
    printf 'expected validator to report %s: %s\n' "$invalid_message" "$invalid_path" >&2
    exit 1
  fi
done

outside_repo_output="$(cd "$temp_dir" && "$validator" 2>&1)" || outside_repo_status=$?
if [ "${outside_repo_status:-0}" -eq 0 ]; then
  printf 'expected validator without explicit paths to reject a non-repository directory\n' >&2
  exit 1
fi

if ! grep -Fq 'must run from a Git repository when no asset paths are provided' <<<"$outside_repo_output"; then
  printf 'expected validator to explain the missing Git repository, got: %s\n' "$outside_repo_output" >&2
  exit 1
fi

subdirectory_output="$(cd "$repo_root/scripts" && "$validator")"
if [ "$subdirectory_output" != "asset filename conventions passed (1 file checked)" ]; then
  printf "expected validator to discover tracked assets from a repository subdirectory, got: %s\n" "$subdirectory_output" >&2
  exit 1
fi

default_repo="$temp_dir/default-repository"
mkdir -p "$default_repo"/{brand,icons,illustrations,logos,social,exports}
git -C "$default_repo" init --quiet
git -C "$default_repo" config user.email "asset-validator@example.com"
git -C "$default_repo" config user.name "Asset validator test"

empty_default_output="$(cd "$default_repo" && "$validator")"
if [ "$empty_default_output" != "asset filename conventions passed (0 files checked)" ]; then
  printf "expected validator to accept empty managed asset directories, got: %s\n" "$empty_default_output" >&2
  exit 1
fi

for directory in brand icons illustrations logos social exports; do
  touch "$default_repo/$directory/fideslayer-$directory.svg"
done
git -C "$default_repo" add brand icons illustrations logos social exports

touch "$default_repo/logos/FidesLayer-untracked.svg"

default_output="$(cd "$default_repo" && "$validator")"
if [ "$default_output" != "asset filename conventions passed (6 files checked)" ]; then
  printf "expected validator to discover tracked assets in every managed directory, got: %s\n" "$default_output" >&2
  exit 1
fi

touch "$default_repo/logos/FidesLayer tracked.svg"
git -C "$default_repo" add "logos/FidesLayer tracked.svg"
whitespace_output="$(cd "$default_repo" && "$validator" 2>&1)" || whitespace_status=$?
if [ "${whitespace_status:-0}" -eq 0 ]; then
  printf "expected validator to reject an invalid tracked filename discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: logos/FidesLayer tracked.svg" <<<"$whitespace_output"; then
  printf "expected validator to preserve whitespace in the tracked filename diagnostic, got: %s\n" "$whitespace_output" >&2
  exit 1
fi
