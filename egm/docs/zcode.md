# ZCode integration

ZCode satisfies EGM's hard requirement: the `Agent` tool spawns subagents in
fresh contexts with no conversation history. That freshness is the Goldfish
mechanism; everything else in this guide is adaptation detail.

## Invocation and resources

Install the plugin from a local test marketplace, then start messages with
`/egm-brainstorm`, `/egm-draft`, `/egm-review`, or `/egm-lite` (or pick the
skill from the composer picker). Skills retain
`disable-model-invocation: true` from upstream: if the `Skill` tool refuses
one, read its `SKILL.md` and follow it in the same thread — this is EGM's
documented pattern for harnesses that gate skill invocation. To run another
EGM skill mid-review (for example `egm-review-loop` or `egm-resolve` during
Stages 7 and 9), read its `SKILL.md` and follow it in the same thread. Keep
drafting and orchestration in the main context.

ZCode substitutes `${CLAUDE_PLUGIN_ROOT}` in skill bodies. Use that resolved
absolute root for `agents/`, `resources/`, and `docs/`. Never guess an install
cache path or search another installed copy. Review targets and generated
artifacts belong to the user's workspace, not the plugin cache. Pass absolute
resource and target paths to each reviewer.

## Subagent dispatch (Goldfish isolation)

ZCode plugins cannot register named subagent types, so EGM's named dispatch
(`subagent_type: egm-zoom-out`) is unavailable. Always use the
harness-agnostic fallback, which the upstream skills already document: spawn a
**general-purpose** subagent, pass it the resolved absolute path of its persona
file (`${CLAUDE_PLUGIN_ROOT}/agents/<file>.md`), its document standard
(`${CLAUDE_PLUGIN_ROOT}/resources/document_standards/<name>.md`), and tell it
to read the persona (and standard) before reviewing. Personas already mandate
read-only behavior; reinforce it when spawning.

Dispatch reviewers **directly from the main context**. Do not rely on
`egm-synthesizer` nesting: ZCode subagent nesting is not a verified capability
in this environment. The main context collects reviewer outputs and writes the
stage report itself. If a future ZCode version supports nested agents and you
verify it, `egm-synthesizer` may be used per upstream rules.

Keep review stages 5, 6, 7, 8, and 9 sequential. Parallelize only reviewers
within the current stage: launch them as multiple `Agent` calls in a single
response, then wait for all of them before writing the report. Uninterrupted
mode skips human checkpoints, not these stage dependencies.

## Artifacts and paths

Write briefs, drafts, and reports to the user's working directory (the active
ZCode workspace). Do not use session scratch directories: deliverables must
outlive the session. If the user's instructions file (`AGENTS.md`) has a line
`EGM artifact directory: <path>`, write there instead; resolve a relative path
against the working directory, and confirm with the user before writing to a
path that resolves outside the workspace. Create the folder if it does not
exist.

## Interactive gates

Use ZCode's structured question tool (`AskUserQuestion`) for the single-select
checkpoint gates, respecting EGM's interaction invariants: exactly one
question per call, `multiSelect: false`, the primary default action as the
first option, no `(Recommended)` prefix on any option, non-empty visible chat
text before the call, and the gate as the sole tool call in that response
step. Ask open-ended inputs (file paths, lists) in plain chat.

## Tools and environment notes

* ZCode environments may not expose dedicated `Grep`/`Glob` tools to
  subagents; reviewers may use read-only `Bash` commands (`grep`, `rg`,
  `find`) or `Read`. Personas stay read-only either way.
* Per-subagent model selection and reasoning effort are configurable in ZCode
  agent definitions, but this adapter keeps all reviewers on the harness
  default. Role-to-model assignment is a deliberate follow-up, not part of
  this build.
* Headless/unattended runs: EGM's linked-file approval step says to leave
  unapproved links out and continue; follow that.
* Plugin-level permission prompts behave per ZCode's normal permission mode;
  EGM installs no permission hooks of its own.

## Usage profiles and quota control

Each goldfish reviewer is a separate subagent; reviewer count is the quota
knob on subscription plans. Measured on the 2026-11-30 trial (single
feature-spec run): ~300k subagent tokens total, ~35–75k per reviewer.

Default profiles, in order of preference:

| Profile | When | Reviewers | Rough cost |
|---|---|---|---|
| `egm-lite` | quick checks, plan sketches | 1 | ~35–75k |
| `egm-review` feature-spec (Stages 5–8, uninterrupted) | real design docs | 7 | ~300k |
| `egm-review` full (Stages 5–9 + resolve) | explicit request only | 10+ | ~450k+ |

Quota rules: default to `egm-lite` unless the user asks for a full review;
prefer uninterrupted mode (fewer orchestration turns); never re-run a stage
unless the document changed (EGM already caps re-audits at 1); skip Stage 9
when the document has no implementation-plan section; mention the reviewer
count and approximate token cost to the user before dispatching Stages 5–8.

## Not an officially supported Google product

Upstream: https://github.com/google/elephant-goldfish-model (Apache-2.0).
This adapter build differs from upstream only in harness integration files
(`docs/zcode.md`, patched `execution_instructions.md`, skill header lines,
plugin manifest); personas and document standards are byte-identical copies.
