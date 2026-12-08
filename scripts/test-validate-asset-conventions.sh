#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
validator="$repo_root/scripts/validate-asset-conventions.sh"
# Git hooks can export repository-local variables. Do not let those redirect
# fixture operations into the caller's index, worktree, or object directory.
while IFS= read -r git_variable; do
  unset "$git_variable"
done < <(git rev-parse --local-env-vars)
# Child run of the isolation self-check below: probe the inherited index, then stop.
# A bare ASSET_TEST_GIT_PROBE_REPO export must not skip the suite silently.
if [ -n "${ASSET_TEST_GIT_PROBE_REPO:-}" ]; then
  if [ "${ASSET_TEST_GIT_PROBE_CHILD:-}" != 1 ]; then
    printf 'ASSET_TEST_GIT_PROBE_REPO is set without ASSET_TEST_GIT_PROBE_CHILD=1; unset it to run the suite\n' >&2
    exit 1
  fi
  git -C "$ASSET_TEST_GIT_PROBE_REPO" read-tree --empty
  exit 0
fi

temp_dir="$(mktemp -d)"
tmp_compatible_directory=''
trap 'rm -rf "$temp_dir" "$tmp_compatible_directory"' EXIT

# Run this script as a child with a sentinel index. Shortcut-free: no extra helpers.
git_isolation_probe_repo="$temp_dir/git-isolation-probe"
git init --quiet "$git_isolation_probe_repo"
git_isolation_sentinel="$temp_dir/git-isolation-sentinel-index"
printf '%s\n' 'sentinel' > "$git_isolation_sentinel"
if ! GIT_INDEX_FILE="$git_isolation_sentinel" ASSET_TEST_GIT_PROBE_CHILD=1 ASSET_TEST_GIT_PROBE_REPO="$git_isolation_probe_repo" bash "${BASH_SOURCE[0]}"; then
  printf 'expected git isolation self-check child run to succeed\n' >&2
  exit 1
fi
if ASSET_TEST_GIT_PROBE_REPO="$git_isolation_probe_repo" bash "${BASH_SOURCE[0]}" >/dev/null 2>&1; then
  printf 'expected a bare ASSET_TEST_GIT_PROBE_REPO to fail instead of skipping the suite\n' >&2
  exit 1
fi
if [ "$(cat "$git_isolation_sentinel")" != 'sentinel' ]; then
  printf 'expected inherited GIT_INDEX_FILE to stay out of fixture git state, but the sentinel index changed\n' >&2
  exit 1
fi

create_mock_stat_bin() {
  local mock_stat_bin="$temp_dir/mock-stat-bin-$1"
  mkdir "$mock_stat_bin"
  # shellcheck disable=SC2016 # The single quotes intentionally preserve mock-script variables.
  printf '%s\n' \
    '#!/usr/bin/env sh' \
    'case "$1" in' \
    '  -c)' \
    '    if [ "$MOCK_STAT_GNU_STATUS" -eq 0 ]; then' \
    '      printf "%s\\n" "$MOCK_STAT_GNU_OUTPUT"' \
    '    else' \
    '      exit "$MOCK_STAT_GNU_STATUS"' \
    '    fi' \
    '    ;;' \
    '  -f)' \
    '    if [ "$MOCK_STAT_BSD_STATUS" -eq 0 ]; then' \
    '      printf "%s\\n" "$MOCK_STAT_BSD_OUTPUT"' \
    '    else' \
    '      exit "$MOCK_STAT_BSD_STATUS"' \
    '    fi' \
    '    ;;' \
    '  *)' \
    '    exit 1' \
    '    ;;' \
    'esac' > "$mock_stat_bin/stat"
  chmod +x "$mock_stat_bin/stat"
  printf '%s\n' "$mock_stat_bin"
}

valid_asset="$temp_dir/fideslayer-mark.svg"
second_valid_asset="$temp_dir/fideslayer-wordmark.svg"
dimensioned_asset="$temp_dir/fideslayer-og-1200x630.png"
placeholder_asset="$temp_dir/.gitkeep"
invalid_asset="$temp_dir/FidesLayer Mark.svg"
invalid_extension="$temp_dir/fideslayer-mark.SVG"
missing_extension_asset="$temp_dir/fideslayer-mark"
multiple_extension_asset="$temp_dir/fideslayer.mark.svg"
newline_filename_asset="$temp_dir/fideslayer
mark.svg"
carriage_return_filename_asset="${temp_dir}/fideslayer"$'\r'"mark.svg"
tab_filename_asset="${temp_dir}/fideslayer"$'\t'"mark.svg"
form_feed_filename_asset="${temp_dir}/fideslayer"$'\f'"mark.svg"
vertical_tab_filename_asset="${temp_dir}/fideslayer"$'\v'"mark.svg"
backspace_filename_asset="${temp_dir}/fideslayer"$'\b'"mark.svg"
unicode_filename_asset="$temp_dir/fideslayer-é.svg"
directory_asset="$temp_dir/fideslayer-directory.svg"
missing_asset="$temp_dir/fideslayer-missing.svg"
linked_asset="$temp_dir/fideslayer-linked.svg"
linked_parent_directory="$temp_dir/fideslayer-linked-parent"
linked_parent_asset="$linked_parent_directory/fideslayer-mark.svg"
linked_ancestor_directory="$temp_dir/fideslayer-linked-ancestor"
linked_ancestor_asset="$linked_ancestor_directory/nested/fideslayer-mark.svg"
hardlink_target="$temp_dir/fideslayer-hardlink-target.svg"
hardlinked_asset="$temp_dir/fideslayer-hardlinked.svg"
hardlinked_placeholder_directory="$temp_dir/placeholder-hardlink"
hardlinked_placeholder="$hardlinked_placeholder_directory/.gitkeep"
dash_prefixed_asset="$temp_dir/-fideslayer.svg"
consecutive_dash_asset="$temp_dir/fideslayer--mark.svg"
trailing_dash_asset="$temp_dir/fideslayer-.svg"
touch "$valid_asset" "$second_valid_asset" "$dimensioned_asset" "$placeholder_asset" "$invalid_asset" "$invalid_extension"
touch "$missing_extension_asset" "$multiple_extension_asset"
touch "$consecutive_dash_asset"
touch "$trailing_dash_asset"
touch "$newline_filename_asset"
touch "$carriage_return_filename_asset"
touch "$tab_filename_asset"
touch "$form_feed_filename_asset"
touch "$vertical_tab_filename_asset"
touch "$backspace_filename_asset"
touch "$unicode_filename_asset"
touch "$dash_prefixed_asset"
mkdir "$directory_asset"
ln -s "$valid_asset" "$linked_asset"
ln -s "$temp_dir" "$linked_parent_directory"
mkdir -p "$temp_dir/fideslayer-real-ancestor/nested"
touch "$temp_dir/fideslayer-real-ancestor/nested/fideslayer-mark.svg"
ln -s "$temp_dir/fideslayer-real-ancestor" "$linked_ancestor_directory"

# macOS provides /var as a compatibility symlink to /private/var. Asset paths
# below the temp root must remain valid through that system-owned alias.
physical_temp_dir="$(cd -P "$temp_dir" && pwd)"
if [ "$(readlink /var 2>/dev/null || true)" = 'private/var' ] && [[ "$physical_temp_dir" == /private/var/* ]]; then
  var_compatible_asset="/var/${physical_temp_dir#/private/var/}/fideslayer-mark.svg"
  var_compatible_output="$("$validator" "$var_compatible_asset")"
  if [ "$var_compatible_output" != 'asset filename conventions passed (1 file checked)' ]; then
    printf 'expected validator to accept an asset path through the macOS /var compatibility symlink, got: %s\n' "$var_compatible_output" >&2
    exit 1
  fi

  physical_var_asset="$physical_temp_dir/fideslayer-mark.svg"
  var_alias_duplicate_output="$("$validator" "$var_compatible_asset" "$physical_var_asset")"
  if [ "$var_alias_duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
    printf 'expected validator to deduplicate macOS /var and /private/var aliases, got: %s\n' "$var_alias_duplicate_output" >&2
    exit 1
  fi
fi

# macOS also exposes /tmp as a compatibility symlink to /private/tmp. A valid
# explicitly supplied asset path through that system-owned alias must remain
# valid, just like the /var alias above.
if [ "$(readlink /tmp 2>/dev/null || true)" = 'private/tmp' ]; then
  tmp_compatible_directory="$(mktemp -d /tmp/fideslayer-assets-XXXXXX)"
  tmp_compatible_asset="$tmp_compatible_directory/fideslayer-mark.svg"
  touch "$tmp_compatible_asset"
  tmp_compatible_output="$("$validator" "$tmp_compatible_asset")"
  if [ "$tmp_compatible_output" != 'asset filename conventions passed (1 file checked)' ]; then
    printf 'expected validator to accept an asset path through the macOS /tmp compatibility symlink, got: %s\n' "$tmp_compatible_output" >&2
    exit 1
  fi

  physical_tmp_compatible_asset="$(cd -P "$tmp_compatible_directory" && pwd)/fideslayer-mark.svg"
  tmp_alias_duplicate_output="$("$validator" "$tmp_compatible_asset" "$physical_tmp_compatible_asset")"
  if [ "$tmp_alias_duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
    printf 'expected validator to deduplicate macOS /tmp and /private/tmp aliases, got: %s\n' "$tmp_alias_duplicate_output" >&2
    exit 1
  fi

  rm -rf "$tmp_compatible_directory"
fi

help_output="$("$validator" --help)"
if ! grep -Fqx 'Usage: validate-asset-conventions.sh [--] [ASSET_PATH...]' <<<"$help_output"; then
  printf 'expected validator help to describe explicit asset paths, got: %s\n' "$help_output" >&2
  exit 1
fi

short_help_output="$("$validator" -h)"
if [ "$short_help_output" != "$help_output" ]; then
  printf 'expected validator short help to match long help, got: %s\n' "$short_help_output" >&2
  exit 1
fi

# Help is available before default-mode Git discovery, so it remains usable
# from outside a repository when contributors need to inspect the CLI contract.
outside_repo_help_output="$(cd "$temp_dir" && "$validator" --help)"
if [ "$outside_repo_help_output" != "$help_output" ]; then
  printf 'expected validator help outside a Git repository to match repository help, got: %s\n' "$outside_repo_help_output" >&2
  exit 1
fi

literal_help_path="$temp_dir/--help"
literal_short_help_path="$temp_dir/-h"
literal_delimiter_path="$temp_dir/--"
touch "$literal_help_path" "$literal_short_help_path" "$literal_delimiter_path"

literal_help_output="$(cd "$temp_dir" && "$validator" -- --help 2>&1)" || literal_help_status=$?
if [ "${literal_help_status:-0}" -eq 0 ]; then
  printf 'expected validator to validate a literal --help path after the delimiter\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: --help (' <<<"$literal_help_output"; then
  printf 'expected validator to treat --help as a literal path after the delimiter, got: %s\n' "$literal_help_output" >&2
  exit 1
fi

literal_short_help_output="$(cd "$temp_dir" && "$validator" -- -h 2>&1)" || literal_short_help_status=$?
if [ "${literal_short_help_status:-0}" -eq 0 ]; then
  printf 'expected validator to validate a literal -h path after the delimiter\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: -h (' <<<"$literal_short_help_output"; then
  printf 'expected validator to treat -h as a literal path after the delimiter, got: %s\n' "$literal_short_help_output" >&2
  exit 1
fi

literal_delimiter_output="$(cd "$temp_dir" && "$validator" -- -- 2>&1)" || literal_delimiter_status=$?
if [ "${literal_delimiter_status:-0}" -eq 0 ]; then
  printf 'expected validator to validate a literal -- path after the delimiter\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: -- (' <<<"$literal_delimiter_output"; then
  printf 'expected validator to treat a second -- as a literal path after the delimiter, got: %s\n' "$literal_delimiter_output" >&2
  exit 1
fi

help_with_trailing_path_output="$(cd "$temp_dir" && "$validator" --help "$invalid_asset" 2>&1)" || help_with_trailing_path_status=$?
if [ "${help_with_trailing_path_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject --help followed by another argument instead of printing help\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: --help (use lowercase kebab-case with one extension after a single dot)' <<<"$help_with_trailing_path_output"; then
  printf 'expected validator to process --help itself as a literal explicit path when not the sole argument, got: %s\n' "$help_with_trailing_path_output" >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: $invalid_asset (use lowercase kebab-case with one extension after a single dot)" <<<"$help_with_trailing_path_output"; then
  printf 'expected validator to keep checking asset paths after a literal --help path, got: %s\n' "$help_with_trailing_path_output" >&2
  exit 1
fi

short_help_with_trailing_path_output="$(cd "$temp_dir" && "$validator" -h "$invalid_asset" 2>&1)" || short_help_with_trailing_path_status=$?
if [ "${short_help_with_trailing_path_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject -h followed by another argument instead of printing help\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: -h (use lowercase kebab-case with one extension after a single dot)' <<<"$short_help_with_trailing_path_output"; then
  printf 'expected validator to process -h itself as a literal explicit path when not the sole argument, got: %s\n' "$short_help_with_trailing_path_output" >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: $invalid_asset (use lowercase kebab-case with one extension after a single dot)" <<<"$short_help_with_trailing_path_output"; then
  printf 'expected validator to keep checking asset paths after a literal -h path, got: %s\n' "$short_help_with_trailing_path_output" >&2
  exit 1
fi

# Keep failure diagnostics on stderr, with no success output on stdout.
diagnostic_status=0
"$validator" "$invalid_asset" > "$temp_dir/diagnostic.stdout" 2> "$temp_dir/diagnostic.stderr" || diagnostic_status=$?
if [ "$diagnostic_status" -ne 1 ] || [ -s "$temp_dir/diagnostic.stdout" ]; then
  printf 'expected invalid filename validation to exit 1 with empty stdout\n' >&2
  exit 1
fi
if [ "$(< "$temp_dir/diagnostic.stderr")" != "invalid asset filename: $invalid_asset (use lowercase kebab-case with one extension after a single dot)" ]; then
  printf 'expected the complete invalid filename diagnostic on stderr\n' >&2
  exit 1
fi

valid_output="$("$validator" "$valid_asset" "$placeholder_asset")"
if [ "$valid_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to ignore .gitkeep placeholders, got: %s\n' "$valid_output" >&2
  exit 1
fi

dimensioned_output="$("$validator" "$dimensioned_asset")"
if [ "$dimensioned_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to accept a fixed-dimension raster export filename, got: %s\n' "$dimensioned_output" >&2
  exit 1
fi

space_parent_directory="$temp_dir/Brand Assets"
mkdir "$space_parent_directory"
touch "$space_parent_directory/fideslayer-mark.svg"
space_parent_output="$("$validator" "$space_parent_directory/fideslayer-mark.svg")"
if [ "$space_parent_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to accept a valid filename in a parent directory containing spaces, got: %s\n' "$space_parent_output" >&2
  exit 1
fi

# A space in the filename stays invalid even when its parent directory has
# spaces. This locks the filename-only space rule against a directory leak.
space_parent_invalid_asset="$space_parent_directory/FidesLayer Mark.svg"
touch "$space_parent_invalid_asset"
space_parent_invalid_output="$("$validator" "$space_parent_invalid_asset" 2>&1)" || space_parent_invalid_status=$?
if [ "${space_parent_invalid_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a filename containing a space in a parent directory containing spaces\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: $space_parent_invalid_asset (" <<<"$space_parent_invalid_output"; then
  printf 'expected validator to report the spaced filename in a parent directory containing spaces, got: %s\n' "$space_parent_invalid_output" >&2
  exit 1
fi

space_grandparent_directory="$space_parent_directory/Export Subdir"
mkdir "$space_grandparent_directory"
touch "$space_grandparent_directory/fideslayer-mark.svg"
space_grandparent_output="$("$validator" "$space_grandparent_directory/fideslayer-mark.svg")"
if [ "$space_grandparent_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to accept a valid filename in a grandparent directory containing spaces, got: %s\n' "$space_grandparent_output" >&2
  exit 1
fi

delimited_valid_output="$("$validator" -- "$valid_asset")"
if [ "$delimited_valid_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to accept a valid explicit asset path after the delimiter, got: %s\n' "$delimited_valid_output" >&2
  exit 1
fi

newline_filename_output="$("$validator" "$newline_filename_asset" 2>&1)" || newline_filename_status=$?
if [ "${newline_filename_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an asset filename containing a newline\n' >&2
  exit 1
fi

# Unlike grep's newline-separated patterns, this requires the entire filename.
if [[ "$newline_filename_output" != *"invalid asset filename: $newline_filename_asset ("* ]]; then
  printf 'expected validator to preserve newline-containing filename diagnostics, got: %s\n' "$newline_filename_output" >&2
  exit 1
fi

carriage_return_filename_output="$("$validator" "$carriage_return_filename_asset" 2>&1)" || carriage_return_filename_status=$?
if [ "${carriage_return_filename_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an explicitly supplied asset filename containing a carriage return\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: $carriage_return_filename_asset (" <<<"$carriage_return_filename_output"; then
  printf 'expected validator to preserve carriage-return-containing explicit filename diagnostics, got: %s\n' "$carriage_return_filename_output" >&2
  exit 1
fi

# An explicit path with a tab, form feed, vertical tab or backspace must fail
# with its full name, like the newline and carriage-return cases. The
# tracked-path discovery case for a tab is further below
# (relative_tab_tracked_asset).
control_character_names=(tab "form feed" "vertical tab" backspace)
control_character_assets=("$tab_filename_asset" "$form_feed_filename_asset" "$vertical_tab_filename_asset" "$backspace_filename_asset")
for index in "${!control_character_assets[@]}"; do
  control_character_name="${control_character_names[$index]}"
  control_character_asset="${control_character_assets[$index]}"
  control_character_status=0
  control_character_output="$("$validator" "$control_character_asset" 2>&1)" || control_character_status=$?
  if [ "$control_character_status" -eq 0 ]; then
    printf 'expected validator to reject an explicitly supplied asset filename containing a %s\n' "$control_character_name" >&2
    exit 1
  fi

  if ! grep -Fq "invalid asset filename: $control_character_asset (" <<<"$control_character_output"; then
    printf 'expected validator to preserve %s-containing explicit filename diagnostics, got: %s\n' "$control_character_name" "$control_character_output" >&2
    exit 1
  fi
done

unicode_filename_output="$("$validator" "$unicode_filename_asset" 2>&1)" || unicode_filename_status=$?
if [ "${unicode_filename_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a Unicode asset filename\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: $unicode_filename_asset (" <<<"$unicode_filename_output"; then
  printf 'expected validator to preserve Unicode filename diagnostics, got: %s\n' "$unicode_filename_output" >&2
  exit 1
fi

# A named pipe exists but is not a regular asset file. An existence-only
# path check would let its valid filename pass the remaining validation.
fifo_asset="$temp_dir/fideslayer-pipe.svg"
mkfifo "$fifo_asset"
fifo_output="$("$validator" "$fifo_asset" 2>&1)" || fifo_status=$?
if [ "${fifo_status:-0}" -ne 1 ]; then
  printf 'expected validator to reject a named pipe with exit status 1\n' >&2
  exit 1
fi
if [ "$fifo_output" != "invalid asset path: $fifo_asset (expected a regular file)" ]; then
  printf 'expected validator to report a named pipe as non-regular, got: %s\n' "$fifo_output" >&2
  exit 1
fi

linked_parent_output="$("$validator" "$linked_parent_asset" 2>&1)" || linked_parent_status=$?
if [ "${linked_parent_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an asset path through a symlinked directory\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $linked_parent_asset (expected a regular file)" <<<"$linked_parent_output"; then
  printf 'expected validator to report a symlinked parent directory, got: %s\n' "$linked_parent_output" >&2
  exit 1
fi

relative_linked_parent_output="$(cd "$linked_parent_directory" && "$validator" fideslayer-mark.svg 2>&1)" || relative_linked_parent_status=$?
if [ "${relative_linked_parent_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a relative asset path from a symlinked parent directory\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset path: fideslayer-mark.svg (expected a regular file)' <<<"$relative_linked_parent_output"; then
  printf 'expected validator to report a relative asset path through a symlinked parent directory, got: %s\n' "$relative_linked_parent_output" >&2
  exit 1
fi

linked_parent_with_valid_asset_output="$("$validator" "$valid_asset" "$linked_parent_asset" 2>&1)" || linked_parent_with_valid_asset_status=$?
if [ "${linked_parent_with_valid_asset_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a symlinked parent even when its target was validated first\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $linked_parent_asset (expected a regular file)" <<<"$linked_parent_with_valid_asset_output"; then
  printf 'expected validator to report a symlinked parent after validating its target, got: %s\n' "$linked_parent_with_valid_asset_output" >&2
  exit 1
fi

linked_ancestor_output="$("$validator" "$linked_ancestor_asset" 2>&1)" || linked_ancestor_status=$?
if [ "${linked_ancestor_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an asset path through a symlinked ancestor directory\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $linked_ancestor_asset (expected a regular file)" <<<"$linked_ancestor_output"; then
  printf 'expected validator to report a symlinked ancestor directory, got: %s\n' "$linked_ancestor_output" >&2
  exit 1
fi

dash_prefixed_output="$(cd "$temp_dir" && "$validator" -- -fideslayer.svg 2>&1)" || dash_prefixed_status=$?
if [ "${dash_prefixed_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a dash-prefixed filename\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset filename: -fideslayer.svg (' <<<"$dash_prefixed_output"; then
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

# An empty expanded argument is still an explicit path, not default discovery,
# with or without the -- delimiter. The empty path leaves two spaces in the
# diagnostic, so match the stable prefix and suffix, not the exact text.
empty_path_forms=("" "--")
for empty_path_form in "${empty_path_forms[@]}"; do
  empty_path_status=0
  if [ -n "$empty_path_form" ]; then
    empty_path_output="$("$validator" "$empty_path_form" '' 2>&1)" || empty_path_status=$?
  else
    empty_path_output="$("$validator" '' 2>&1)" || empty_path_status=$?
  fi
  if [ "$empty_path_status" -ne 1 ]; then
    printf 'expected validator to reject an empty explicit path (form: %s) with status 1\n' "${empty_path_form:-plain}" >&2
    exit 1
  fi

  if [[ "$empty_path_output" != 'invalid asset path: '*' (expected a regular file)' ]]; then
    printf 'expected validator to report the empty explicit path (form: %s), got: %s\n' "${empty_path_form:-plain}" "$empty_path_output" >&2
    exit 1
  fi
done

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

duplicate_output="$("$validator" "$valid_asset" "$valid_asset")"
if [ "$duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to deduplicate a repeated explicit asset path, got: %s\n' "$duplicate_output" >&2
  exit 1
fi

invalid_duplicate_output="$("$validator" "$invalid_asset" "$invalid_asset" 2>&1)" || invalid_duplicate_status=$?
if [ "${invalid_duplicate_status:-0}" -ne 1 ]; then
  printf 'expected validator to retain failure for a repeated invalid asset path\n' >&2
  exit 1
fi

if [ "$invalid_duplicate_output" != "invalid asset filename: $invalid_asset (use lowercase kebab-case with one extension after a single dot)" ]; then
  printf 'expected exactly one complete diagnostic for a repeated invalid asset path, got: %s\n' "$invalid_duplicate_output" >&2
  exit 1
fi

equivalent_duplicate_output="$("$validator" "$valid_asset" "$temp_dir/./fideslayer-mark.svg")"
if [ "$equivalent_duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to deduplicate equivalent explicit asset paths, got: %s\n' "$equivalent_duplicate_output" >&2
  exit 1
fi

# Keep every seen identity, not just the most recently checked asset.
non_adjacent_duplicate_output="$("$validator" "$valid_asset" "$second_valid_asset" "$valid_asset")"
if [ "$non_adjacent_duplicate_output" != 'asset filename conventions passed (2 files checked)' ]; then
  printf 'expected validator to deduplicate non-adjacent repeated asset paths, got: %s\n' "$non_adjacent_duplicate_output" >&2
  exit 1
fi

mkdir "$temp_dir/nested"
parent_directory_duplicate_output="$("$validator" "$valid_asset" "$temp_dir/nested/../fideslayer-mark.svg")"
if [ "$parent_directory_duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to deduplicate parent-directory-equivalent explicit asset paths, got: %s\n' "$parent_directory_duplicate_output" >&2
  exit 1
fi

# On a case-insensitive filesystem (macOS's default APFS), two explicit paths
# that differ only in directory case can still resolve to the same file. The
# validator must deduplicate them by identity, not by the literal path string.
case_insensitive_probe_dir="$temp_dir/CaseProbe"
mkdir "$case_insensitive_probe_dir"
if [ -d "$temp_dir/caseprobe" ]; then
  mixed_case_directory="$temp_dir/MixedCaseDir"
  lower_case_directory="$temp_dir/mixedcasedir"
  mkdir "$mixed_case_directory"
  touch "$mixed_case_directory/fideslayer-mark.svg"
  case_insensitive_duplicate_output="$("$validator" "$mixed_case_directory/fideslayer-mark.svg" "$lower_case_directory/fideslayer-mark.svg")"
  if [ "$case_insensitive_duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
    printf 'expected validator to deduplicate case-differing paths to the same file, got: %s\n' "$case_insensitive_duplicate_output" >&2
    exit 1
  fi
fi

# When device:inode metadata cannot be parsed from either stat dialect, the
# validator falls back to deduplicating by resolved directory path plus
# filename. Force that fallback with a mock stat that answers link-count
# queries correctly but returns an unparseable value for device:inode
# queries, so this branch is not silently left uncovered.
no_inode_stat_bin="$temp_dir/mock-stat-bin-no-inode"
mkdir "$no_inode_stat_bin"
# shellcheck disable=SC2016 # The single quotes intentionally preserve mock-script variables.
printf '%s\n' \
  '#!/usr/bin/env sh' \
  'format="$2"' \
  'case "$1" in' \
  '  -c)' \
  '    if [ "$format" = "%d:%i" ]; then' \
  '      printf "not-an-inode\n"' \
  '    else' \
  '      printf "1\n"' \
  '    fi' \
  '    ;;' \
  '  -f)' \
  '    if [ "$format" = "%d:%i" ]; then' \
  '      printf "not-an-inode\n"' \
  '    else' \
  '      printf "1\n"' \
  '    fi' \
  '    ;;' \
  '  *)' \
  '    exit 1' \
  '    ;;' \
  'esac' > "$no_inode_stat_bin/stat"
chmod +x "$no_inode_stat_bin/stat"

no_inode_duplicate_output="$(PATH="$no_inode_stat_bin:$PATH" "$validator" "$valid_asset" "$temp_dir/./fideslayer-mark.svg")"
if [ "$no_inode_duplicate_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to deduplicate equivalent explicit asset paths via the resolved-path fallback when device:inode metadata is unavailable, got: %s\n' "$no_inode_duplicate_output" >&2
  exit 1
fi

no_inode_distinct_output="$(PATH="$no_inode_stat_bin:$PATH" "$validator" "$valid_asset" "$second_valid_asset")"
if [ "$no_inode_distinct_output" != 'asset filename conventions passed (2 files checked)' ]; then
  printf 'expected validator to treat distinct filenames as distinct via the resolved-path fallback when device:inode metadata is unavailable, got: %s\n' "$no_inode_distinct_output" >&2
  exit 1
fi

# Non-adjacent repeats must also dedupe through the resolved-path fallback key.
no_inode_non_adjacent_output="$(PATH="$no_inode_stat_bin:$PATH" "$validator" "$valid_asset" "$second_valid_asset" "$temp_dir/./fideslayer-mark.svg")"
if [ "$no_inode_non_adjacent_output" != 'asset filename conventions passed (2 files checked)' ]; then
  printf 'expected validator to deduplicate non-adjacent repeated paths via the resolved-path fallback, got: %s\n' "$no_inode_non_adjacent_output" >&2
  exit 1
fi

# Identical filenames in different directories are distinct assets. The
# fallback key must retain the directory rather than deduplicate by basename.
no_inode_other_directory="$temp_dir/no-inode-other-directory"
mkdir "$no_inode_other_directory"
touch "$no_inode_other_directory/fideslayer-mark.svg"
no_inode_same_basename_output="$(PATH="$no_inode_stat_bin:$PATH" "$validator" "$valid_asset" "$no_inode_other_directory/fideslayer-mark.svg")"
if [ "$no_inode_same_basename_output" != 'asset filename conventions passed (2 files checked)' ]; then
  printf 'expected resolved-path fallback to distinguish identical filenames in different directories, got: %s\n' "$no_inode_same_basename_output" >&2
  exit 1
fi

# The resolved-path fallback above canonicalizes the asset's parent directory
# with `cd -P`. If that directory becomes unresolvable at that exact point
# (for example a concurrent removal), the validator must report the asset as
# invalid and keep checking the rest of the arguments instead of letting the
# failure escape as an uncaught `set -e` abort that silently drops every
# remaining asset path. Force that failure deterministically with a mock
# `dirname` that reports an unresolvable parent only for this asset, layered
# on the no-inode stat mock so execution reaches the fallback at all.
unresolvable_parent_bin="$temp_dir/mock-bin-unresolvable-parent"
mkdir "$unresolvable_parent_bin"
cp "$no_inode_stat_bin/stat" "$unresolvable_parent_bin/stat"
real_dirname_bin="$(command -v dirname)"
vanished_parent_directory="$temp_dir/fideslayer-vanished-parent"
cat > "$unresolvable_parent_bin/dirname" <<EOF
#!/usr/bin/env sh
if [ "\$1" = '--' ] && [ "\$2" = "$valid_asset" ]; then
  printf '%s\n' "$vanished_parent_directory"
  exit 0
fi
exec "$real_dirname_bin" "\$@"
EOF
chmod +x "$unresolvable_parent_bin/dirname"

unresolvable_parent_output="$(PATH="$unresolvable_parent_bin:$PATH" "$validator" "$valid_asset" "$invalid_asset" 2>&1)" || unresolvable_parent_status=$?
if [ "${unresolvable_parent_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an asset whose resolved-path fallback parent directory is unresolvable\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $valid_asset (expected a regular file)" <<<"$unresolvable_parent_output"; then
  printf 'expected validator to report the unresolvable resolved-path fallback parent directory, got: %s\n' "$unresolvable_parent_output" >&2
  exit 1
fi

# The second, unrelated invalid asset must still be reached and reported,
# proving the validator kept processing arguments after the fallback failure
# instead of a `set -e` abort silently dropping the rest of the argument list.
if ! grep -Fq "invalid asset filename: $invalid_asset (" <<<"$unresolvable_parent_output"; then
  printf 'expected validator to keep checking later asset paths after the unresolvable fallback parent directory, got: %s\n' "$unresolvable_parent_output" >&2
  exit 1
fi

gnu_stat_bin="$(create_mock_stat_bin gnu)"
gnu_stat_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=1 MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT=255 PATH="$gnu_stat_bin:$PATH" "$validator" "$valid_asset")"
if [ "$gnu_stat_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to prefer GNU stat link counts, got: %s\n' "$gnu_stat_output" >&2
  exit 1
fi

bsd_stat_bin="$(create_mock_stat_bin bsd)"
bsd_stat_output="$(MOCK_STAT_GNU_STATUS=1 MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT=1 PATH="$bsd_stat_bin:$PATH" "$validator" "$valid_asset")"
if [ "$bsd_stat_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to fall back to BSD stat link counts, got: %s\n' "$bsd_stat_output" >&2
  exit 1
fi

empty_bsd_stat_bin="$(create_mock_stat_bin empty-bsd)"
empty_bsd_stat_output="$(MOCK_STAT_GNU_STATUS=1 MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT='' PATH="$empty_bsd_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || empty_bsd_stat_status=$?
if [ "${empty_bsd_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an empty BSD link count\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: )" <<<"$empty_bsd_stat_output"; then
  printf 'expected validator to preserve empty BSD link-count diagnostics, got: %s\n' "$empty_bsd_stat_output" >&2
  exit 1
fi

malformed_bsd_stat_bin="$(create_mock_stat_bin malformed-bsd)"
malformed_bsd_stat_output="$(MOCK_STAT_GNU_STATUS=1 MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT=not-a-number PATH="$malformed_bsd_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || malformed_bsd_stat_status=$?
if [ "${malformed_bsd_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a malformed BSD link count\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: not-a-number)" <<<"$malformed_bsd_stat_output"; then
  printf 'expected validator to preserve malformed BSD link-count diagnostics, got: %s\n' "$malformed_bsd_stat_output" >&2
  exit 1
fi

bsd_hardlink_target="$temp_dir/fideslayer-bsd-hardlink-target.svg"
bsd_hardlinked_asset="$temp_dir/fideslayer-bsd-hardlinked.svg"
touch "$bsd_hardlink_target"
ln "$bsd_hardlink_target" "$bsd_hardlinked_asset"
bsd_hardlink_stat_bin="$(create_mock_stat_bin bsd-hardlink)"
bsd_hardlink_output="$(MOCK_STAT_GNU_STATUS=1 MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT=2 PATH="$bsd_hardlink_stat_bin:$PATH" "$validator" "$bsd_hardlinked_asset" 2>&1)" || bsd_hardlink_status=$?
if [ "${bsd_hardlink_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject hard links reported by BSD stat\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $bsd_hardlinked_asset (expected an unlinked regular file)" <<<"$bsd_hardlink_output"; then
  printf 'expected validator to reject BSD stat hard links, got: %s\n' "$bsd_hardlink_output" >&2
  exit 1
fi

zero_link_stat_bin="$(create_mock_stat_bin zero-link)"
zero_link_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=0 MOCK_STAT_BSD_STATUS=1 PATH="$zero_link_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || zero_link_status=$?
if [ "${zero_link_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a zero link count\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $valid_asset (expected an unlinked regular file)" <<<"$zero_link_output"; then
  printf 'expected validator to reject a zero link count, got: %s\n' "$zero_link_output" >&2
  exit 1
fi

leading_zero_link_stat_bin="$(create_mock_stat_bin leading-zero-link)"
leading_zero_link_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=01 MOCK_STAT_BSD_STATUS=1 PATH="$leading_zero_link_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || leading_zero_link_status=$?
if [ "${leading_zero_link_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a leading-zero link count\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $valid_asset (expected an unlinked regular file)" <<<"$leading_zero_link_output"; then
  printf 'expected validator to reject a leading-zero link count, got: %s\n' "$leading_zero_link_output" >&2
  exit 1
fi

signed_link_stat_bin="$(create_mock_stat_bin signed-link)"
signed_link_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=+1 MOCK_STAT_BSD_STATUS=1 PATH="$signed_link_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || signed_link_status=$?
if [ "${signed_link_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a signed link count\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: +1)" <<<"$signed_link_output"; then
  printf 'expected validator to preserve signed link-count diagnostics, got: %s\n' "$signed_link_output" >&2
  exit 1
fi

oversized_link_stat_bin="$(create_mock_stat_bin oversized-link)"
oversized_link_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=184467440737095516160 MOCK_STAT_BSD_STATUS=1 PATH="$oversized_link_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || oversized_link_status=$?
if [ "${oversized_link_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an oversized link count\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: $valid_asset (expected an unlinked regular file)" <<<"$oversized_link_output"; then
  printf 'expected validator to reject an oversized link count, got: %s\n' "$oversized_link_output" >&2
  exit 1
fi

unavailable_stat_bin="$(create_mock_stat_bin unavailable)"
unavailable_stat_output="$(MOCK_STAT_GNU_STATUS=3 MOCK_STAT_BSD_STATUS=7 PATH="$unavailable_stat_bin:$PATH" "$validator" "$valid_asset" "$second_valid_asset" 2>&1)" || unavailable_stat_status=$?
if [ "${unavailable_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject unavailable link-count metadata\n' >&2
  exit 1
fi

if ! grep -Fq "unable to read link count: $valid_asset (stat -c exited 3, stat -f exited 7)" <<<"$unavailable_stat_output"; then
  printf 'expected validator to explain unavailable link-count metadata with both stat exit statuses, got: %s\n' "$unavailable_stat_output" >&2
  exit 1
fi

# A metadata failure must not abort validation before later paths are checked.
if ! grep -Fq "unable to read link count: $second_valid_asset (stat -c exited 3, stat -f exited 7)" <<<"$unavailable_stat_output"; then
  printf 'expected validator to keep checking later asset paths after unavailable link-count metadata, got: %s\n' "$unavailable_stat_output" >&2
  exit 1
fi

malformed_stat_bin="$(create_mock_stat_bin malformed)"
malformed_stat_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=not-a-number MOCK_STAT_BSD_STATUS=1 PATH="$malformed_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || malformed_stat_status=$?
if [ "${malformed_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject malformed link-count metadata\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: not-a-number)" <<<"$malformed_stat_output"; then
  printf 'expected validator to report malformed link-count metadata, got: %s\n' "$malformed_stat_output" >&2
  exit 1
fi

malformed_gnu_stat_bin="$(create_mock_stat_bin malformed-gnu)"
malformed_gnu_stat_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=not-a-number MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT=1 PATH="$malformed_gnu_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || malformed_gnu_stat_status=$?
if [ "${malformed_gnu_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject malformed GNU link-count metadata without falling back to BSD stat\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: not-a-number)" <<<"$malformed_gnu_stat_output"; then
  printf 'expected validator to preserve malformed GNU link-count diagnostics, got: %s\n' "$malformed_gnu_stat_output" >&2
  exit 1
fi

empty_gnu_stat_bin="$(create_mock_stat_bin empty-gnu)"
empty_gnu_stat_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT='' MOCK_STAT_BSD_STATUS=0 MOCK_STAT_BSD_OUTPUT=1 PATH="$empty_gnu_stat_bin:$PATH" "$validator" "$valid_asset" 2>&1)" || empty_gnu_stat_status=$?
if [ "${empty_gnu_stat_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an empty GNU link count without falling back to BSD stat\n' >&2
  exit 1
fi

if ! grep -Fq "invalid link count: $valid_asset (got: )" <<<"$empty_gnu_stat_output"; then
  printf 'expected validator to preserve empty GNU link-count diagnostics, got: %s\n' "$empty_gnu_stat_output" >&2
  exit 1
fi

valid_gnu_stat_bin="$(create_mock_stat_bin valid-gnu)"
valid_gnu_stat_output="$(MOCK_STAT_GNU_STATUS=0 MOCK_STAT_GNU_OUTPUT=1 MOCK_STAT_BSD_STATUS=0 PATH="$valid_gnu_stat_bin:$PATH" "$validator" "$valid_asset" "$second_valid_asset" 2>&1)" || valid_gnu_stat_status=$?
if [ "${valid_gnu_stat_status:-0}" -ne 0 ]; then
  printf 'expected validator to accept other valid assets with a valid GNU link count, got: %s\n' "$valid_gnu_stat_output" >&2
  exit 1
fi

if [ "$valid_gnu_stat_output" != 'asset filename conventions passed (2 files checked)' ]; then
  printf 'expected validator to pass other valid assets with a valid GNU link count, got: %s\n' "$valid_gnu_stat_output" >&2
  exit 1
fi

# One asset with a malformed link count must not stop the check of the others:
# the mock stat is malformed for fideslayer-mark.svg only. The valid second
# asset must raise no diagnostic, and the invalid third asset must still be
# reported, which shows the loop kept going.
mixed_stat_bin="$temp_dir/mock-stat-bin-mixed"
mkdir "$mixed_stat_bin"
# shellcheck disable=SC2016 # The single quotes intentionally preserve mock-script variables.
printf '%s\n' \
  '#!/usr/bin/env sh' \
  'case "$3" in' \
  '  *fideslayer-mark.svg) printf "not-a-number\\n" ;;' \
  '  *) exec "$MOCK_REAL_STAT" "$@" ;;' \
  'esac' > "$mixed_stat_bin/stat"
chmod +x "$mixed_stat_bin/stat"
mixed_stat_status=0
mixed_stat_output="$(MOCK_REAL_STAT="$(command -v stat)" PATH="$mixed_stat_bin:$PATH" "$validator" "$valid_asset" "$second_valid_asset" "$invalid_asset" 2>&1)" || mixed_stat_status=$?
if [ "$mixed_stat_status" -ne 1 ]; then
  printf 'expected validator to exit 1 for one malformed link count, got status %s\n' "$mixed_stat_status" >&2
  exit 1
fi

mixed_stat_expected="invalid link count: $valid_asset (got: not-a-number)
invalid asset filename: $invalid_asset (use lowercase kebab-case with one extension after a single dot)"
if [ "$mixed_stat_output" != "$mixed_stat_expected" ]; then
  printf 'expected the malformed link-count and invalid filename diagnostics only, got: %s\n' "$mixed_stat_output" >&2
  exit 1
fi

touch "$hardlink_target"
ln "$hardlink_target" "$hardlinked_asset"
mkdir "$hardlinked_placeholder_directory"
ln "$hardlink_target" "$hardlinked_placeholder"

invalid_output="$("$validator" "$invalid_asset" "$invalid_extension" "$missing_extension_asset" "$multiple_extension_asset" "$consecutive_dash_asset" "$trailing_dash_asset" "$directory_asset" "$missing_asset" "$linked_asset" "$hardlinked_asset" "$hardlinked_placeholder" 2>&1)" || invalid_status=$?
if [ "${invalid_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject invalid asset paths\n' >&2
  exit 1
fi

invalid_paths=("$invalid_asset" "$invalid_extension" "$missing_extension_asset" "$multiple_extension_asset" "$consecutive_dash_asset" "$trailing_dash_asset" "$directory_asset" "$missing_asset" "$linked_asset" "$hardlinked_asset" "$hardlinked_placeholder")
invalid_messages=("invalid asset filename" "invalid asset filename" "invalid asset filename" "invalid asset filename" "invalid asset filename" "invalid asset filename" "invalid asset path" "invalid asset path" "invalid asset path" "invalid asset path" "invalid asset path")
for index in "${!invalid_paths[@]}"; do
  invalid_path="${invalid_paths[$index]}"
  invalid_message="${invalid_messages[$index]}"
  # The trailing " (" ends the path, so fideslayer-mark cannot match the
  # fideslayer-mark.SVG diagnostic line.
  if ! grep -Fq "$invalid_message: $invalid_path (" <<<"$invalid_output"; then
    printf 'expected validator to report %s: %s\n' "$invalid_message" "$invalid_path" >&2
    exit 1
  fi
done

foreign_locale_output="$(LC_ALL=tr_TR.UTF-8 LANG=tr_TR.UTF-8 "$validator" "$valid_asset" "$invalid_asset" 2>&1)" || foreign_locale_status=$?
if [ "${foreign_locale_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject an invalid filename under a foreign locale\n' >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: $invalid_asset (" <<<"$foreign_locale_output"; then
  printf 'expected validator filename checks to be locale-independent, got: %s\n' "$foreign_locale_output" >&2
  exit 1
fi

outside_repo_output="$(cd "$temp_dir" && "$validator" 2>&1)" || outside_repo_status=$?
if [ "${outside_repo_status:-0}" -eq 0 ]; then
  printf 'expected validator without explicit paths to reject a non-repository directory\n' >&2
  exit 1
fi

if ! grep -Fq 'must run from a Git repository when no asset paths are provided' <<<"$outside_repo_output"; then
  printf 'expected validator to explain the missing Git repository, got: %s\n' "$outside_repo_output" >&2
  exit 1
fi

# A corrupted index makes `git ls-files` itself fail. The default discovery
# mode must surface that failure loudly instead of treating the empty output
# from the failed command as "zero tracked assets" and reporting success.
corrupt_index_repo="$temp_dir/corrupt-index-repository"
mkdir "$corrupt_index_repo"
git -C "$corrupt_index_repo" init --quiet
printf 'not a git index\n' > "$corrupt_index_repo/.git/index"
corrupt_index_output="$(cd "$corrupt_index_repo" && "$validator" 2>&1)" || corrupt_index_status=$?
if [ "${corrupt_index_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a git ls-files failure instead of reporting zero tracked assets\n' >&2
  exit 1
fi

if ! grep -Fq 'failed to list tracked assets via git ls-files' <<<"$corrupt_index_output"; then
  printf 'expected validator to report the git ls-files failure, got: %s\n' "$corrupt_index_output" >&2
  exit 1
fi

repository_checked_count=0
while IFS= read -r -d '' repository_asset_path; do
  if [ "${repository_asset_path##*/}" != '.gitkeep' ]; then
    repository_checked_count=$((repository_checked_count + 1))
  fi
done < <(git -C "$repo_root" ls-files -z -- brand icons illustrations logos social exports)

repository_file_label='files'
if [ "$repository_checked_count" -eq 1 ]; then
  repository_file_label='file'
fi

subdirectory_output="$(cd "$repo_root/scripts" && "$validator")"
expected_subdirectory_output="asset filename conventions passed ($repository_checked_count $repository_file_label checked)"
if [ "$subdirectory_output" != "$expected_subdirectory_output" ]; then
  printf "expected validator to discover tracked assets from a repository subdirectory, got: %s\n" "$subdirectory_output" >&2
  exit 1
fi

# Managed directories can contain nested source/export groups. Default Git
# discovery must validate their tracked files, not only direct children.
nested_repo="$temp_dir/nested-repository"
mkdir -p "$nested_repo/logos/product/dark"
git -C "$nested_repo" init --quiet
touch "$nested_repo/logos/product/dark/fideslayer-mark.svg"
git -C "$nested_repo" add logos
nested_output="$(cd "$nested_repo" && "$validator")"
if [ "$nested_output" != 'asset filename conventions passed (1 file checked)' ]; then
  printf 'expected validator to discover a nested tracked asset, got: %s\n' "$nested_output" >&2
  exit 1
fi

mkdir -p "$nested_repo/logos/product/dark/deeper/deepest"
touch "$nested_repo/logos/product/dark/Invalid.svg" "$nested_repo/logos/product/dark/deeper/deepest/Invalid.svg"
git -C "$nested_repo" add logos
nested_invalid_status=0
nested_invalid_output="$(cd "$nested_repo" && "$validator" 2>&1)" || nested_invalid_status=$?
if [ "$nested_invalid_status" -ne 1 ]; then
  printf 'expected validator to exit 1 for invalid nested tracked filenames, got status %s\n' "$nested_invalid_status" >&2
  exit 1
fi
for nested_invalid_path in logos/product/dark/Invalid.svg logos/product/dark/deeper/deepest/Invalid.svg; do
  if ! grep -Fq "invalid asset filename: $nested_invalid_path (" <<<"$nested_invalid_output"; then
    printf 'expected validator to preserve the nested tracked filename diagnostic for %s, got: %s\n' "$nested_invalid_path" "$nested_invalid_output" >&2
    exit 1
  fi
done
# The valid sibling in the same folder must not be reported.
if grep -Fq 'logos/product/dark/fideslayer-mark.svg' <<<"$nested_invalid_output"; then
  printf 'expected validator not to report the valid nested sibling, got: %s\n' "$nested_invalid_output" >&2
  exit 1
fi

# A repository containing tracked placeholders is not the same as an empty
# index: the listing must hold each .gitkeep, and the validator must not count
# them as assets.
placeholder_repo="$temp_dir/placeholder-repository"
managed_directories=(brand icons illustrations logos social exports)
mkdir -p "$placeholder_repo"
git -C "$placeholder_repo" init --quiet
for directory in "${managed_directories[@]}"; do
  mkdir "$placeholder_repo/$directory"
  touch "$placeholder_repo/$directory/.gitkeep"
done
git -C "$placeholder_repo" add "${managed_directories[@]}"
placeholder_listing="$(git -C "$placeholder_repo" ls-files -- "${managed_directories[@]}")"
expected_placeholder_listing="$(printf '%s/.gitkeep\n' "${managed_directories[@]}" | LC_ALL=C sort)"
if [ "$placeholder_listing" != "$expected_placeholder_listing" ]; then
  printf 'expected the placeholder repository to track one .gitkeep per managed directory, got: %s\n' "$placeholder_listing" >&2
  exit 1
fi

placeholder_default_output="$(cd "$placeholder_repo" && "$validator")"
if [ "$placeholder_default_output" != 'asset filename conventions passed (0 files checked)' ]; then
  printf 'expected validator to exclude tracked placeholders from the asset count, got: %s\n' "$placeholder_default_output" >&2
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

# Default discovery must not expand to unrelated tracked files or directories
# that merely share a managed directory's prefix.
mkdir "$default_repo/logos-archive"
touch "$default_repo/Invalid Root.svg" "$default_repo/logos-archive/Invalid Archive.svg"
git -C "$default_repo" add -- "Invalid Root.svg" "logos-archive/Invalid Archive.svg"
# The assignment sits in the if condition so set -e does not abort before the message.
if ! unmanaged_output="$(cd "$default_repo" && "$validator" 2>&1)" || [ "$unmanaged_output" != "asset filename conventions passed (6 files checked)" ]; then
  printf "expected validator to ignore tracked files outside managed directories, got: %s\n" "$unmanaged_output" >&2
  exit 1
fi
# Untrack the invalid fixtures so later default-discovery cases do not see them.
git -C "$default_repo" rm --quiet --cached -- "Invalid Root.svg" "logos-archive/Invalid Archive.svg"

# A tracked asset remains in the index after an unstaged deletion. Default
# discovery must report the missing file instead of silently skipping it.
rm "$default_repo/logos/fideslayer-logos.svg"
default_deleted_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_deleted_status=$?
if [ "${default_deleted_status:-0}" -eq 0 ]; then
  printf 'expected validator to reject a tracked asset deleted from the working tree\n' >&2
  exit 1
fi

if ! grep -Fq 'invalid asset path: logos/fideslayer-logos.svg (expected a regular file)' <<<"$default_deleted_output"; then
  printf 'expected validator to report the missing tracked asset, got: %s\n' "$default_deleted_output" >&2
  exit 1
fi
touch "$default_repo/logos/fideslayer-logos.svg"

ln -s fideslayer-logos.svg "$default_repo/logos/fideslayer-symlinked.svg"
git -C "$default_repo" add "logos/fideslayer-symlinked.svg"
default_symlink_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_symlink_status=$?
if [ "${default_symlink_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked symlinked asset discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: logos/fideslayer-symlinked.svg (expected a regular file)" <<<"$default_symlink_output"; then
  printf "expected validator to reject a tracked symlink discovered by default, got: %s\n" "$default_symlink_output" >&2
  exit 1
fi

git -C "$default_repo" rm --quiet --cached "logos/fideslayer-symlinked.svg"
rm "$default_repo/logos/fideslayer-symlinked.svg"

ln "$default_repo/logos/fideslayer-logos.svg" "$default_repo/logos/fideslayer-hardlinked.svg"
git -C "$default_repo" add "logos/fideslayer-hardlinked.svg"
default_hardlink_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_hardlink_status=$?
if [ "${default_hardlink_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked hard-linked asset discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: logos/fideslayer-hardlinked.svg (expected an unlinked regular file)" <<<"$default_hardlink_output"; then
  printf "expected validator to reject a tracked hard link discovered by default, got: %s\n" "$default_hardlink_output" >&2
  exit 1
fi

git -C "$default_repo" rm --quiet --cached "logos/fideslayer-hardlinked.svg"
rm "$default_repo/logos/fideslayer-hardlinked.svg"

ln "$default_repo/logos/fideslayer-logos.svg" "$default_repo/logos/.gitkeep"
git -C "$default_repo" add "logos/.gitkeep"
default_hardlinked_placeholder_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_hardlinked_placeholder_status=$?
if [ "${default_hardlinked_placeholder_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked hard-linked .gitkeep placeholder discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: logos/.gitkeep (expected an unlinked regular file)" <<<"$default_hardlinked_placeholder_output"; then
  printf "expected validator to reject a tracked hard-linked .gitkeep placeholder, got: %s\n" "$default_hardlinked_placeholder_output" >&2
  exit 1
fi

git -C "$default_repo" rm --quiet --cached "logos/.gitkeep"
rm "$default_repo/logos/.gitkeep"

touch "$default_repo/logos/FidesLayer tracked.svg"
git -C "$default_repo" add "logos/FidesLayer tracked.svg"
whitespace_output="$(cd "$default_repo" && "$validator" 2>&1)" || whitespace_status=$?
if [ "${whitespace_status:-0}" -eq 0 ]; then
  printf "expected validator to reject an invalid tracked filename discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: logos/FidesLayer tracked.svg (" <<<"$whitespace_output"; then
  printf "expected validator to preserve whitespace in the tracked filename diagnostic, got: %s\n" "$whitespace_output" >&2
  exit 1
fi

newline_tracked_asset="$default_repo/logos/fideslayer
newline.svg"
touch "$newline_tracked_asset"
git -C "$default_repo" add -- "$newline_tracked_asset"
default_newline_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_newline_status=$?
if [ "${default_newline_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked filename containing a newline discovered by default\n" >&2
  exit 1
fi

relative_newline_tracked_asset="logos/fideslayer
newline.svg"
if [[ "$default_newline_output" != *"invalid asset filename: $relative_newline_tracked_asset ("* ]]; then
  printf "expected validator to preserve the newline-containing tracked filename diagnostic, got: %s\n" "$default_newline_output" >&2
  exit 1
fi

carriage_return_tracked_asset="${default_repo}/logos/fideslayer"$'\r'"mark.svg"
touch "$carriage_return_tracked_asset"
git -C "$default_repo" add -- "$carriage_return_tracked_asset"
default_carriage_return_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_carriage_return_status=$?
if [ "${default_carriage_return_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked filename containing a carriage return discovered by default\n" >&2
  exit 1
fi

relative_carriage_return_tracked_asset="logos/fideslayer"$'\r'"mark.svg"
if ! grep -Fq "invalid asset filename: $relative_carriage_return_tracked_asset (" <<<"$default_carriage_return_output"; then
  printf "expected validator to preserve the carriage-return-containing tracked filename diagnostic, got: %s\n" "$default_carriage_return_output" >&2
  exit 1
fi

tab_tracked_asset="${default_repo}/logos/fideslayer"$'\t'"mark.svg"
touch "$tab_tracked_asset"
git -C "$default_repo" add -- "$tab_tracked_asset"
default_tab_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_tab_status=$?
if [ "${default_tab_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked filename containing a tab discovered by default\n" >&2
  exit 1
fi

relative_tab_tracked_asset="logos/fideslayer"$'\t'"mark.svg"
if ! grep -Fq "invalid asset filename: $relative_tab_tracked_asset (" <<<"$default_tab_output"; then
  printf "expected validator to preserve the tab-containing tracked filename diagnostic, got: %s\n" "$default_tab_output" >&2
  exit 1
fi

# The default tracked-path mode receives filenames directly from Git. Cover a
# leading dash here so a future change cannot accidentally treat it as an option.
dash_tracked_asset="$default_repo/logos/-fideslayer.svg"
touch "$dash_tracked_asset"
git -C "$default_repo" add -- "$dash_tracked_asset"
default_dash_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_dash_status=$?
if [ "${default_dash_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked filename beginning with a dash discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: logos/-fideslayer.svg (" <<<"$default_dash_output"; then
  printf "expected validator to preserve the dash-prefixed tracked filename diagnostic, got: %s\n" "$default_dash_output" >&2
  exit 1
fi

# A gitlink (mode 160000) is how Git records a submodule commit in the index.
# It has no working-tree regular file behind it, so default tracked-asset
# discovery must reject it the same way it rejects any other non-regular path.
git -C "$default_repo" update-index --add --cacheinfo 160000,4b825dc642cb6eb9a060e54bf8d69288fbee4904,logos/fideslayer-gitlink
default_gitlink_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_gitlink_status=$?
if [ "${default_gitlink_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a tracked gitlink discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset path: logos/fideslayer-gitlink (expected a regular file)" <<<"$default_gitlink_output"; then
  printf "expected validator to reject a tracked gitlink discovered by default, got: %s\n" "$default_gitlink_output" >&2
  exit 1
fi

# Default discovery reads Git's index, so a hidden tracked filename must not
# bypass the kebab-case convention just because shell globs would skip it.
hidden_tracked_asset="$default_repo/logos/.fideslayer.svg"
touch "$hidden_tracked_asset"
git -C "$default_repo" add -- "$hidden_tracked_asset"
default_hidden_output="$(cd "$default_repo" && "$validator" 2>&1)" || default_hidden_status=$?
if [ "${default_hidden_status:-0}" -eq 0 ]; then
  printf "expected validator to reject a hidden tracked filename discovered by default\n" >&2
  exit 1
fi

if ! grep -Fq "invalid asset filename: logos/.fideslayer.svg (" <<<"$default_hidden_output"; then
  printf "expected validator to preserve the hidden tracked filename diagnostic, got: %s\n" "$default_hidden_output" >&2
  exit 1
fi

# The asset-conventions workflow relies on a current checkout action,
# validation commands, and concurrency cancellation. Guard the exact workflow
# contract so a future edit cannot silently drop any of those protections.
workflow_file="$repo_root/.github/workflows/asset-conventions.yml"
if ! grep -Fqx '  contents: read' "$workflow_file"; then
  printf "expected asset-conventions workflow to retain read-only contents permission, got:\n%s\n" \
    "$(cat "$workflow_file")" >&2
  exit 1
fi

# Each step must be a whole line (a commented-out step does not count) and
# must come after the previous one, so lint runs before validation.
previous_step_line=0
for expected_step in \
  '      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1' \
  '        run: shellcheck scripts/validate-asset-conventions.sh scripts/test-validate-asset-conventions.sh' \
  '        run: bash scripts/validate-asset-conventions.sh' \
  '        run: bash scripts/test-validate-asset-conventions.sh'; do
  step_line="$(grep -Fnx "$expected_step" "$workflow_file" | head -n 1 | cut -d: -f1 || true)"
  if [ -z "$step_line" ] || [ "$step_line" -le "$previous_step_line" ]; then
    printf "expected asset-conventions workflow to include %s as a whole line after line %s, got:\n%s\n" \
      "$expected_step" "$previous_step_line" "$(cat "$workflow_file")" >&2
    exit 1
  fi
  previous_step_line="$step_line"
done

# The job needs a timeout so a hung suite cannot run for the six-hour default.
# The suite takes about 30 seconds, so any value up to 15 minutes keeps ample
# headroom; the exact value can be tuned in the workflow alone.
if ! grep -Eqx '    timeout-minutes: ([1-9]|1[0-5])' "$workflow_file"; then
  printf "expected asset-conventions workflow to set a job timeout of at most 15 minutes, got:\n%s\n" \
    "$(cat "$workflow_file")" >&2
  exit 1
fi

# shellcheck disable=SC2016 # GitHub expression must remain a literal workflow contract.
if ! grep -Fq 'group: ${{ github.workflow }}-${{ github.ref }}' "$workflow_file"; then
  printf "expected asset-conventions workflow to define the concurrency group, got:\n%s\n" "$(cat "$workflow_file")" >&2
  exit 1
fi

if ! grep -Fq 'cancel-in-progress: true' "$workflow_file"; then
  printf "expected asset-conventions workflow to cancel in-progress runs, got:\n%s\n" "$(cat "$workflow_file")" >&2
  exit 1
fi

# The icons/ directory's README entry calls out favicon exports, which are
# commonly distributed as .ico files. .gitattributes must mark them binary
# like the other raster formats so Git never attempts LF normalization on
# their bytes. Inspect effective attributes so a later rule overriding the
# binary macro cannot silently re-enable text normalization or text merging.
if ! favicon_attributes="$(git -C "$repo_root" check-attr diff merge text -- icons/favicon.ico icons/nested/favicon.ico)"; then
  printf "expected git check-attr to read effective .ico attributes, got: %s\n" "$favicon_attributes" >&2
  exit 1
fi
expected_favicon_attributes='icons/favicon.ico: diff: unset
icons/favicon.ico: merge: unset
icons/favicon.ico: text: unset
icons/nested/favicon.ico: diff: unset
icons/nested/favicon.ico: merge: unset
icons/nested/favicon.ico: text: unset'
if [ "$favicon_attributes" != "$expected_favicon_attributes" ]; then
  printf "expected effective .ico attributes to disable diff, merge, and text, got:\n%s\n" "$favicon_attributes" >&2
  exit 1
fi

# The .mp4 videos are stored in Git LFS. The validator checks names and file
# types only, so a tracked LFS pointer file must pass like the real video.
mp4_attributes="$(git -C "$repo_root" check-attr filter diff merge text -- exports/videos/example.mp4)"
expected_mp4_attributes='exports/videos/example.mp4: filter: lfs
exports/videos/example.mp4: diff: lfs
exports/videos/example.mp4: merge: lfs
exports/videos/example.mp4: text: unset'
if [ "$mp4_attributes" != "$expected_mp4_attributes" ]; then
  printf "expected effective .mp4 attributes to use the lfs filter, diff and merge and disable text, got:\n%s\n" "$mp4_attributes" >&2
  exit 1
fi

lfs_repo="$temp_dir/lfs-repository"
mkdir -p "$lfs_repo/exports/videos"
git -C "$lfs_repo" init --quiet
printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%064d\nsize 1\n' 0 >"$lfs_repo/exports/videos/example.mp4"
git -C "$lfs_repo" add -- exports/videos/example.mp4
if ! lfs_output="$(cd "$lfs_repo" && "$validator" 2>&1)"; then
  printf "expected validator to accept a tracked Git LFS pointer .mp4, got: %s\n" "$lfs_output" >&2
  exit 1
fi
