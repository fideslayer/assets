#!/usr/bin/env bash
set -euo pipefail

# Bracket-expression ranges like [a-z0-9] depend on the active locale's
# collation order; outside C/POSIX they can match unexpected characters
# (or reject expected ones) on some platforms. Pin the locale so filename
# validation behaves identically regardless of the caller's environment.
export LC_ALL=C

if [[ "$#" -eq 1 && ( "$1" == '--help' || "$1" == '-h' ) ]]; then
  printf '%s\n' \
    'Usage: validate-asset-conventions.sh [--] [ASSET_PATH...]' \
    '' \
    'Validate explicit asset paths, or tracked assets in managed directories.' \
    'Use -- before paths that begin with a hyphen.'
  exit 0
fi

asset_paths=()
if [ "$#" -gt 0 ]; then
  if [ "$1" = '--' ]; then
    shift
  fi
  if [ "$#" -eq 0 ]; then
    printf 'expected at least one asset path after --\n' >&2
    exit 1
  fi
  asset_paths=("$@")
else
  if ! repository_root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    printf 'must run from a Git repository when no asset paths are provided\n' >&2
    exit 1
  fi

  cd "$repository_root"

  # `< <(git ls-files ...)` would discard git's exit status: the loop reads
  # until the process substitution's pipe closes regardless of whether the
  # command inside it failed, so a broken index or other git failure would
  # silently look like zero tracked assets instead of an error. Route through
  # a temp file so the exit status can be checked directly.
  tracked_asset_list_file="$(mktemp)"
  trap 'rm -f "$tracked_asset_list_file"' EXIT
  if ! git ls-files -z -- brand icons illustrations logos social exports > "$tracked_asset_list_file"; then
    printf 'failed to list tracked assets via git ls-files\n' >&2
    exit 1
  fi
  while IFS= read -r -d '' asset_path; do
    asset_paths+=("$asset_path")
  done < "$tracked_asset_list_file"
fi

has_symlinked_parent_directory() {
  local parent_directory="$1"
  while :; do
    # macOS exposes /var and /tmp as system compatibility symlinks below
    # /private. They are outside an explicitly supplied asset path's
    # controllable tree, so do not reject otherwise regular absolute paths
    # below those system-owned aliases.
    if [ "$parent_directory" = '/var' ] && [ "$(readlink /var 2>/dev/null || true)" = 'private/var' ]; then
      parent_directory='/'
      continue
    fi
    if [ "$parent_directory" = '/tmp' ] && [ "$(readlink /tmp 2>/dev/null || true)" = 'private/tmp' ]; then
      parent_directory='/'
      continue
    fi
    if [ -L "$parent_directory" ]; then
      return 0
    fi

    local next_parent_directory
    next_parent_directory="$(dirname -- "$parent_directory")"
    if [ "$next_parent_directory" = "$parent_directory" ]; then
      return 1
    fi
    parent_directory="$next_parent_directory"
  done
}

has_error=false
checked_count=0
checked_asset_path_keys=()
for asset_path in "${asset_paths[@]+${asset_paths[@]}}"; do
  if [[ ! -f "$asset_path" || -L "$asset_path" ]]; then
    printf 'invalid asset path: %s (expected a regular file)\n' "$asset_path" >&2
    has_error=true
    continue
  fi

  asset_parent_directory="$(dirname -- "$asset_path")"
  if [[ "$asset_parent_directory" != /* ]]; then
    asset_parent_directory="$PWD/$asset_parent_directory"
  fi
  if has_symlinked_parent_directory "$asset_parent_directory"; then
    printf 'invalid asset path: %s (expected a regular file)\n' "$asset_path" >&2
    has_error=true
    continue
  fi

  stat_path="$asset_path"
  if [[ "$stat_path" == -* ]]; then
    stat_path="./$stat_path"
  fi
  gnu_stat_status=0
  bsd_stat_status=0
  if link_count="$(stat -c '%h' "$stat_path" 2>/dev/null)"; then
    :
  else
    gnu_stat_status=$?
    if link_count="$(stat -f '%l' "$stat_path" 2>/dev/null)"; then
      :
    else
      bsd_stat_status=$?
      printf 'unable to read link count: %s (stat -c exited %s, stat -f exited %s)\n' \
        "$asset_path" "$gnu_stat_status" "$bsd_stat_status" >&2
      has_error=true
      continue
    fi
  fi
  if [[ ! "$link_count" =~ ^[0-9]+$ ]]; then
    printf 'invalid link count: %s (got: %s)\n' "$asset_path" "$link_count" >&2
    has_error=true
    continue
  fi
  if [[ ! "$link_count" =~ ^1$ ]]; then
    printf 'invalid asset path: %s (expected an unlinked regular file)\n' "$asset_path" >&2
    has_error=true
    continue
  fi

  filename="${asset_path##*/}"
  if [ "$filename" = '.gitkeep' ]; then
    continue
  fi

  # Prefer a device:inode key so two paths that resolve to the same file are
  # deduplicated even when they differ only in case on a case-insensitive
  # filesystem (e.g. macOS's default APFS). Fall back to the resolved path
  # string if inode metadata is unavailable.
  inode_key="$(stat -c '%d:%i' "$stat_path" 2>/dev/null || stat -f '%d:%i' "$stat_path" 2>/dev/null || true)"
  if [[ "$inode_key" =~ ^[0-9]+:[0-9]+$ ]]; then
    asset_path_key="$inode_key"
  else
    # A subshell command substitution failing here would otherwise trigger
    # `set -e` and abort the whole script mid-loop, silently skipping every
    # remaining asset path instead of reporting this one and continuing like
    # every other failure mode below.
    if ! asset_directory="$(cd -P -- "$(dirname -- "$asset_path")" 2>/dev/null && pwd -P)"; then
      printf 'invalid asset path: %s (expected a regular file)\n' "$asset_path" >&2
      has_error=true
      continue
    fi
    asset_path_key="$asset_directory/$(basename -- "$asset_path")"
  fi
  is_duplicate=false
  for seen_path_key in "${checked_asset_path_keys[@]+${checked_asset_path_keys[@]}}"; do
    if [ "$seen_path_key" = "$asset_path_key" ]; then
      is_duplicate=true
      break
    fi
  done
  if [ "$is_duplicate" = true ]; then
    continue
  fi
  checked_asset_path_keys+=("$asset_path_key")

  checked_count=$((checked_count + 1))
  if [[ ! "$filename" =~ ^[a-z0-9]+(-[a-z0-9]+)*\.[a-z0-9]+$ ]]; then
    printf 'invalid asset filename: %s (use lowercase kebab-case with one extension after a single dot)\n' "$asset_path" >&2
    has_error=true
  fi
done

if [ "$has_error" = true ]; then
  exit 1
fi

file_label='files'
if [ "$checked_count" -eq 1 ]; then
  file_label='file'
fi

printf 'asset filename conventions passed (%s %s checked)\n' "$checked_count" "$file_label"
