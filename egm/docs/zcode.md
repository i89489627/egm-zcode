# ZCode integration

ZCode satisfies EGM's hard requirement: the `Agent` tool spawns subagents in
fresh contexts with no conversation history. That freshness is the Goldfish
mechanism; everything else in this guide is adaptation detail.

## Invocation and resources

Install the plugin from this marketplace (add the cloned repository directory
via Plugin Marketplace), then start messages with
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

Current ZCode registers a plugin's agents as named subagent types, but their
fresh-context isolation for this build is unverified, so the documented path
remains the harness-agnostic fallback, which the upstream skills already
document: spawn a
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
  default. Since ZCode 4.1.2, harness pairing provides model decorrelation out
  of the box: with GLM-5.4 on the main agent, "Default" subagents run
  GLM-5.3-Flash automatically. That composes with this adapter: fresh context
  removes conversational anchoring, pairing removes shared model-level priors.
  A persistent second agent on the same model was evaluated and rejected
  (2026-12-01): it has neither fresh context nor model decorrelation and only
  duplicates cost. If a stage must pin a model (e.g., Stage 6 Comprehension on
  GLM-5.4), define a dedicated `.zcode/agents/*.md` agent and dispatch it by
  type instead.
* Headless/unattended runs: EGM's linked-file approval step says to leave
  unapproved links out and continue; follow that.
* Plugin-level permission prompts behave per ZCode's normal permission mode;
  EGM installs no permission hooks of its own.

## Usage profiles and quota control

Each goldfish reviewer is a separate subagent; reviewer count is the quota
knob on subscription plans. Measured on the 2026-11-30 trial (single
feature-spec run): ~300k subagent tokens total, ~35–75k per reviewer; a deep
standalone diff review of a whole adapter cost ~567k (use sparingly). On the
plan's credit billing (per-token multipliers, off-peak discount, Flash promo)
the whole 2026-11-30 adoption day — trial, two standalone diff reviews,
mutation-verified fixes — cost ~1.6k credits: ~0.1k goldfish subagents, the
rest main-context re-reads. Reviews that *execute* the tooling (test runs,
mutation suites) are the most expensive profile (~1.9M tokens observed for
one) — budget them for releases, not per-change.

Default profiles, in order of preference:

| Profile | When | Reviewers | Rough cost |
|---|---|---|---|
| `egm-lite` | quick checks, plan sketches, low-stakes drafts | 1 | ~35–75k |
| `egm-review` feature-spec, **interactive** (Stages 5–8 with checkpoint gates) | real design docs | 7 | ~300k |
| `egm-review` feature-spec, uninterrupted | drafts and low-stakes docs only, or explicit request | 7 | ~300k |
| `egm-review` full (Stages 5–9 + resolve) | explicit request only | 10+ | ~450k+ |

Gates are the accountability mechanism, not ceremony: for real design docs
run **interactive** mode so the user approves at each stage boundary
(uninterrupted skips human checkpoints, not stage dependencies — and should
be the exception, not the default). Quota rules: default to `egm-lite`;
never re-run a stage unless the document changed (EGM caps re-audits at 1);
skip Stage 9 when the document has no implementation-plan section; mention
reviewer count and approximate token cost before dispatching Stages 5–8.

**Stop criterion for review loops**: iterate until no open P0/P1 findings
remain; P2–P3 are accepted nits, recorded in the stage report as accepted
trade-offs (upstream's "until critiques become nits" is a bad termination
test — nit supply is infinite, and adversarial pressure invites manufactured
findings).

## Code-task gate ("Mean" review)

Phase 4 of Dave Rensin's essay [Elephants, Goldfish, and the New Golden Age of
Software Engineering](https://drensin.medium.com/elephants-goldfish-and-the-new-golden-age-of-software-engineering-c33641a48874)
applies to implementation work, not only design docs.
After any task that touched code (anything beyond pure `.md`/docs edits),
before declaring the task done:

1. Record the starting baseline (commit + pre-existing working-tree changes)
   in the task checklist before the first edit.
2. Spawn one fresh-context goldfish as a **Mean Code Reviewer** on the full
   task diff (general-purpose subagent, zero conversation history). Stance:
   adversarial, "tear it to shreds"; binary contract (`[✅ LGTM]` or findings
   only, tagged `[P0]`–`[P3]`); rubric: correctness, thread/state safety,
   boundary conditions, error handling, tests for new logic paths, YAGNI,
   contract-tag audit (`[⚠️ UNVERIFIED]` / `[⏳ ACK]` leftovers).
3. Triage findings (PROPOSE FIX / CONTEST) with the user; fix P0–P1; one
   re-review round maximum, then residuals are accepted trade-offs on record.
4. Done = no open P0/P1. Skip the gate only when the user explicitly waives
   it for a low-stakes change.

## Attaching a real codebase ("peanuts and hay")

The essay's recursive README hierarchy is a prerequisite, not an optional
extra: review stages that check reuse (zoom-out standard §4), fit with the
codebase (egm-codebase-details), and implementation readiness cannot run
against a repository that has no context hierarchy — the 2026-11-30 trial
goldfish correctly refused the reuse vector for exactly this reason.

Before reviewing design docs against an existing repository:

1. If the repo lacks a README hierarchy, run `egm-bootstrap` first
   (recursive per-directory READMEs; worker cap ≤5 parallel subagents per
   subtree — budget accordingly, quota knob applies). Humans review and fix
   leaf-level summaries; upstream expects ~50% of leaf summaries to need
   fixes.
2. Build `GoldfishContext` for review stages from that README hierarchy plus
   the `egm-codebase-details` persona output — not from raw source dumps.
3. Only then dispatch `egm-review`; reuse verification becomes executable
   and Stage 9 gains a real baseline.

## Not an officially supported Google product

This ZCode adapter is an independent community port; it is not affiliated
with, endorsed by, or supported by Google LLC or the upstream EGM authors.

Upstream: https://github.com/google/elephant-goldfish-model (Apache-2.0).
This adapter build differs from upstream in the harness integration files and
adapter patches listed authoritatively in `UPSTREAM.md` (ZCode skill headers,
patched `execution_instructions.md`, `docs/zcode.md` and a replaced
`docs/harnesses.md`, design-doc template conversion, pruned QA fixtures,
plugin manifest); personas and document standards are byte-identical copies.
