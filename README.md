# EGM for ZCode — community adapter

ZCode adapter of Google's [Elephant-Goldfish-Model](https://github.com/google/elephant-goldfish-model)
(EGM): fresh-context "goldfish" review agents orchestrated by a context-holding
"elephant" session. Upstream v0.2.0, Apache-2.0. This is an independent
community port — not affiliated with, endorsed by, or supported by Google LLC.

## Layout

```
marketplace.json        plugin marketplace manifest (market: egm-zcode)
egm/                    the plugin (skills, personas, standards, docs/zcode.md)
sync-from-upstream.sh   upstream sync helper
egm-tools/              regen helpers: rebuild two patched files from pristine upstream
tests/                  reproduction, tamper and mutation tests
LICENSE                 Apache-2.0
README.md               this file
```

## Install / update in ZCode

* Install: clone this repository, then **Plugin Marketplace → Add → Add Plugin
  Marketplace** → select the cloned directory → **Personal → egm-zcode
  → egm → Install**.
* Update: pull changes; if `egm/.zcode-plugin/plugin.json` `version` grew,
  refresh/update the plugin in **Settings → Plugin Management**. The market
  source is the cloned directory, so the cache pulls from it.
* Adding the marketplace straight from this GitHub repository (without
  cloning) has not been verified in current ZCode clients; the
  cloned-directory path above is the documented one.

## Versioning

* `egm/.zcode-plugin/plugin.json` `version` is the adapter release (semver);
  every source change that must reach the installed plugin bumps it, and an
  adapter release tag `vX.Y.Z` is created on that commit.
* Upstream reference tags in this repo: `upstream-vX.Y.Z` = pristine upstream
  commit at that version (root layout); `upstream-vX.Y.Z-egm` = the same
  content mirrored into this repo's `egm/` layout (import root commit);
  `upstream-main-YYYYMMDD[-egm]` = a dated snapshot of upstream `main` and its
  mirror (used as the test pin when syncing without a fresh upstream release).
  Do not create bare `v*` tags for upstream refs — those names belong to
  adapter releases here, and the sync tripwire blocks any ref resolving into
  this repo's own history.
* Note: `upstream-v0.1.1` (7595130) is a squash import of upstream main at
  4693375 in `egm/` layout — close to, but not identical with, the upstream
  `v0.1.1` release tag (the two live in different repositories; upstream's
  own `v0.1.0`/`v0.1.1` tags are not published in this repo).
* `egm/UPSTREAM.md` pins the exact upstream version/commit the shipped
  content is based on.

## Sync with upstream

One-time setup: `git remote add upstream https://github.com/google/elephant-goldfish-model`
(the script checks for it and exits with instructions if missing). Sync and
the tests need this remote and network access; the test pins resolve to this
repository's own snapshot tags, which come from origin on clone.

`egm-tools/` holds standalone regen helpers (need `perl`): they rebuild the
two patched files that are hardest to audit by eye — `execution_instructions.md`
(P2–P5) and the design-doc template (P8) — from pristine upstream content,
mirroring the script's patches exactly. `tests/test-sync.sh` (T4) verifies the
mirrors stay in sync; if an anchor drifts, the tools fail loudly instead of
emitting silently-unpatched output.

```sh
./sync-from-upstream.sh          # report: what changed upstream in shipped files
./sync-from-upstream.sh --apply  # apply upstream changes + re-apply adapter patches + verify
./sync-from-upstream.sh --verify # verification greps only (no network)
tests/test-sync.sh               # reproduction + tamper + tripwire tests
tests/mutate.sh                  # mutation testing of the patch set (each mutant must die)
```

`--apply` copies upstream `skills/ agents/ resources/ LICENSE` over the
plugin, re-applies the adapter patch set (header lines, execution-instructions
ZCode entries, pathless-fallback removal, template conversion, prunes) and
runs verification greps. It never touches adapter-owned files
(`docs/zcode.md`, `docs/harnesses.md`, `.zcode-plugin/`, `UPSTREAM.md`). After
applying:

1. Review the diff (`git diff`), resolve any `ATTENTION` warnings from the
   script (upstream may have rewritten a patched file structurally).
2. Update the pin in `egm/UPSTREAM.md` (new upstream SHA, date) and re-pin the
   `upstream-*-egm` / `upstream-*` tag pair used by `tests/test-sync.sh`.
3. Bump the manifest version, commit, tag (e.g. `v0.3.2`), refresh the plugin.

## License

Apache-2.0 — see [`LICENSE`](LICENSE). Upstream Elephant-Goldfish-Model is
© Google LLC; the ZCode adapter modifications are © 2026 the repository
maintainer. The list of files that differ from upstream is in
[`egm/UPSTREAM.md`](egm/UPSTREAM.md).
