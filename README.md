# EGM ZCode adapter — local dev marketplace

ZCode adapter of Google's [Elephant-Goldfish-Model](https://github.com/google/elephant-goldfish-model)
(EGM): fresh-context "goldfish" review agents orchestrated by a context-holding
"elephant" session. Upstream v0.2.0, Apache-2.0.

## Layout

```
plugins/
  marketplace.json        local test marketplace (market: dev-egm-zcode-local)
  egm/                    the plugin (skills, personas, standards, docs/zcode.md)
  README.md               this file
  sync-from-upstream.sh   upstream sync helper
```

## Install / update in ZCode

* Install: **Plugin Marketplace → Add → Add Plugin Marketplace** → paste this
  `plugins/` directory → **Personal → dev-egm-zcode-local → egm → Install**.
* Update: bump `egm/.zcode-plugin/plugin.json` version (and the
  `marketplace.json` entry), commit, then **Refresh/Update** the plugin in the
  UI. The market source is this directory, so the cache pulls from here.
* Management: **Settings → Plugins**.

## Versioning

* `egm/.zcode-plugin/plugin.json` `version` is the adapter release (semver);
  every source change that must reach the installed plugin bumps it.
* Git tags: `upstream-vX.Y.Z` = pristine upstream commit at that version
  (root layout); `upstream-vX.Y.Z-egm` = the same content mirrored into this
  repo's `egm/` layout (import root commit); `v0.2.0`… = adapter releases.
  Do not reuse bare `v*` names for upstream refs — they collide with adapter
  release tags (the sync tripwire blocks them).
* `egm/UPSTREAM.md` pins the exact upstream version/commit the shipped content
  is based on.

## Sync with upstream

One-time setup: `git remote add upstream https://github.com/google/elephant-goldfish-model`
(the script checks for it and exits with instructions if missing).

```sh
./sync-from-upstream.sh          # report: what changed upstream in shipped files
./sync-from-upstream.sh --apply  # apply upstream changes + re-apply adapter patches + verify
./sync-from-upstream.sh --verify # verification greps only (no network)
tests/test-sync.sh               # reproduction + tamper tests (no mutation of the real tree)
tests/mutate.sh                  # mutation testing of the patch set (each mutant must die)
```

`--apply` copies upstream `skills/ agents/ resources/ LICENSE` over the plugin,
re-applies the adapter patch set (header lines, execution-instructions ZCode
entries, pathless-fallback removal, template conversion, prunes) and runs
verification greps. It never touches adapter-owned files (`docs/zcode.md`,
`docs/harnesses.md`, `.zcode-plugin/`, `UPSTREAM.md`). After applying:

1. Review the diff (`git diff`), resolve any `ATTENTION` warnings from the
   script (upstream may have rewritten a patched file structurally).
2. Update the pin in `egm/UPSTREAM.md` (new upstream SHA, date).
3. Bump the manifest version, commit, tag (e.g. `v0.2.1`), update via UI.

## Publishing checklist (done 2026-11-30)

No secrets, no local paths/username in files, external URLs are inert
citations only, manifest declares only `skills` (nothing executes at install),
Apache-2.0 LICENSE + attribution present, skillspector LOW (5/100). Remaining
for a public repo: push to your remote (`git remote add origin <url> && git
push -u origin main --tags`), set your git identity
(`git config user.name/user.email` — currently repo-local placeholder).
