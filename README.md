# FidesLayer Assets

Canonical source for FidesLayer brand and product assets used across the web app, documentation, email, and marketing surfaces.

## Directory layout

- `brand/` — brand guidelines, colors, typography, and usage references
- `logos/` — primary, monochrome, reversed, and product-mark logos. The FidesLayer mark is the Honeycomb: five hexagon cells, one filled (the verified one), in one color. A logo never includes text; put the name beside the mark as plain text where needed.
  - `fideslayer-mark.svg` — the mark in `#111111`, for light backgrounds
  - `fideslayer-mark-reversed.svg` — the mark in `#FFFFFF`, for dark backgrounds
  - `fideslayer-mark-currentcolor.svg` — the mark in `currentColor`, for themeable UI (inline SVG or a CSS mask)
  - `fideslayer-mark-small.svg`, `fideslayer-mark-small-reversed.svg`, `fideslayer-mark-small-currentcolor.svg` — the Small mark: double line weight, outlined fills and a gap around the filled cell, so it reads at 16 to 32 px. Use it for favicons and header marks up to 32 px; use the regular mark from 48 px up
  - `fideslayer-placeholder.svg` — the old placeholder icon; do not use it in new work
- `icons/` — UI and app icons, including favicon exports
  - `fideslayer-favicon.svg` — the Small mark cropped to its cells; it follows the light or dark color scheme
  - `fideslayer-favicon.ico` (16, 32 and 48 px), `fideslayer-favicon-16x16.png`, `fideslayer-favicon-32x32.png` — fallbacks for browsers without SVG favicons
  - `fideslayer-apple-touch-icon-180x180.png` — the mark on white, for iOS home screens
  - `email/` — 48x48 PNG icons for HTML email, because email clients do not render SVG: `fideslayer-mark-small-48x48.png` and `fideslayer-mark-small-reversed-48x48.png` (the Small mark for light and dark backgrounds), and `fideslayer-arrow-right-ink-48x48.png` and `fideslayer-arrow-right-white-48x48.png` (the right arrow in ink and in white). Copied from web `public/email/`, which the passwordless email loads
- `illustrations/` — product and marketing illustrations, and the Hexi mascot in `hexi/`. The broken honeycomb is the Honeycomb mark, cracked, with honey leaking, for error screens (404, error fallback). Scales from 120 px; use 360 to 400 px on full screens.
  - `fideslayer-broken-honeycomb.svg` — the broken honeycomb in `#111111` and `#B45309`, for light backgrounds
  - `fideslayer-broken-honeycomb-reversed.svg` — the broken honeycomb in `#F5F5F5` and `#FBBF24`, for dark backgrounds
  - `hexi/` — Hexi, the FidesLayer mascot: a bee made of honeycomb cells. `fideslayer-hexi.svg` is the base character; put each new personality or variation beside it as `fideslayer-hexi-<name>.svg`; `fideslayer-hexi-angry.svg` is the angry variant used on both LinkedIn banners
- `social/` — Open Graph, social, and presentation exports
  - `fideslayer-linkedin-profile-banner-1584x396.png` — LinkedIn personal profile background; source: `fideslayer-linkedin-profile-banner-1584x396.svg`
  - `fideslayer-linkedin-company-banner-1128x191.png` — LinkedIn company page cover; source: `fideslayer-linkedin-company-banner-1128x191.svg`
- `exports/` — distribution-ready exports generated from source assets; `exports/videos/` holds the docs website videos with their poster frames and captions; a folder holds at most 7 files, so put a new video in its own subfolder, such as `exports/videos/setup-organization/`. The `.mp4` files are stored in Git LFS (see `.gitattributes`): install Git LFS and run `git lfs install` before you clone (in an existing clone, run `git lfs pull` once), and use `lfs: true` when a CI job checks out this repository and reads the videos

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
