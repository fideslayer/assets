# FidesLayer Assets

Canonical source for FidesLayer brand and product assets used across the web app, documentation, email, and marketing surfaces.

## Directory layout

- `brand/` — brand guidelines, colors, typography, and usage references
- `logos/` — primary, monochrome, reversed, and product-mark logos. `fideslayer-mark-small.svg` (ink on light) and `fideslayer-mark-small-reversed.svg` (light on dark) are the owner-approved honeycomb mark, Small size for 32 px and below, exported from Figma. `fideslayer-placeholder.svg` remains for integration scaffolding
- `icons/` — UI and app icons, including favicon exports
- `illustrations/` — product and marketing illustrations
- `social/` — Open Graph, social, and presentation exports
- `exports/` — distribution-ready exports generated from source assets; `exports/videos/` holds the docs website videos with their poster frames and captions. The `.mp4` files are stored in Git LFS (see `.gitattributes`): install Git LFS and run `git lfs install` before you clone (in an existing clone, run `git lfs pull` once), and use `lfs: true` when a CI job checks out this repository and reads the videos

## Asset conventions

- Keep editable/source files alongside their exported formats where practical.
- Use lowercase kebab-case filenames with one lowercase extension, separated by a single dot. Letters and digits are allowed in the name and the extension, for example `fideslayer-mark-2.svg` or `mp4`. Folder names under the managed directories are lowercase kebab-case too. The filename check of `scripts/validate-asset-conventions.sh` skips `.gitkeep` files; its other checks, such as the hard-link check, still apply to them.
- Include dimensions in filenames when an asset has a fixed output size, for example `fideslayer-og-1200x630.png`.
- Prefer SVG for logos and icons; use PNG or WebP for raster artwork and social exports.
- Do not commit secrets, customer data, or assets that are not cleared for FidesLayer use.

## Contribution checklist

1. Add the source asset and every required export in the appropriate directory.
2. Update this README or `brand/` documentation when introducing a new canonical variant.
3. Manually check dimensions, transparency, and light/dark-background legibility before opening a PR.
4. From the repository root, stage every new file, exports included, with `git add -- <asset-path>...`: the no-argument validator skips untracked files. To check new files without staging them, run `bash scripts/validate-asset-conventions.sh -- <asset-path>...` from the repository root and pass every new path. Then run `bash scripts/validate-asset-conventions.sh` and `bash scripts/test-validate-asset-conventions.sh` before opening a PR. The validator enforces lowercase kebab-case filenames and rejects non-regular, symlinked, hard-linked, and asset paths whose parent or ancestor directory is symlinked. On macOS, it permits the system-owned `/var` and `/tmp` compatibility symlinks so valid paths beneath those aliases are accepted. It checks path and filename conventions only; it does not inspect asset contents, dimensions, transparency, or legibility, so perform step 3 separately. With no arguments it validates tracked assets in the managed directories (`brand`, `icons`, `illustrations`, `logos`, `social`, `exports`); you may instead pass one or more explicit asset paths to validate, and should put `--` before any explicit path that begins with a hyphen.
