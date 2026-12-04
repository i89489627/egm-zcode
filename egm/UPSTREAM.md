# Upstream

* **Repo**: https://github.com/google/elephant-goldfish-model
* **Base version**: 0.2.0
* **Base commit**: 95a088f4348798a1e0053d026d27d9b4b81ec613 (tag `upstream-v0.2.0`; upstream's own `v*` tags collide with adapter release tags in this repo, hence the `upstream-*` namespace and the sync tripwire)
* **Synced**: 2026-12-04
* **Upstream main audit** (2026-12-04): `main` as fetched 2026-12-04 @ c01b71c8 (tag `upstream-main-20261204`, egm/-layout mirror `upstream-main-20261204-egm`) audited against this base — the 5 commits on `main` since v0.2.0 at that point (#599, #518, #412, #450, #514) touch only upstream docs, tests and the packaging script; shipped scope (`skills/ agents/ resources/ LICENSE`) is byte-identical to v0.2.0 (0-file diff). Tests pin this snapshot pair; re-pin on the next upstream sync. Commits that reached `main` after the snapshot are not audited here.
* **License**: Apache-2.0 — upstream (c) Google LLC; ZCode adapter port documented in the adapter repository README (market root).

ZCode adapter deltas over upstream (this tree): ZCode header lines in every
`SKILL.md`, `docs/zcode.md` (new), ZCode entries in
`resources/execution_instructions.md`, `docs/harnesses.md` replaced with a
ZCode dispatch reference, pathless-fallback mentions in `egm-review` /
`egm-bootstrap` bodies replaced with the ZCode path, `skills/egm-draft/references/design_doc.md` template
comments converted to visible quotes, `npx prettier` mention removed from
`egm-bootstrap`, QA fixtures (`test_scenarios.yaml`, `agents/openai.yaml`)
pruned, plus `.zcode-plugin/plugin.json` manifest (ZCode-specific).
