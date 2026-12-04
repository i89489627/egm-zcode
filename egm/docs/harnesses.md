# Harness dispatch reference (ZCode build)

Upstream's cross-harness guide is replaced in this ZCode adapter build by this
file. ZCode-specific integration details live in [zcode.md](zcode.md).

## Dispatch rule for this build

* The `Agent` tool (general-purpose type) is the only subagent path: every
  spawn is a fresh context with no conversation history. That satisfies the
  Goldfish isolation requirement.
* Dispatch reviewers **directly from the main context**. Do not use
  `egm-synthesizer` nesting: subagent nesting is not a verified capability in
  ZCode. The main context collects reviewer outputs and writes stage reports.
* ZCode registers a plugin's agents as named subagent types, but their
  isolation for this build is unverified; the verified path stays
  general-purpose dispatch. Pass each reviewer the
  resolved absolute path of its persona file (`agents/<file>.md`) and its
  document standard (`resources/document_standards/<name>.md`), and instruct
  the reviewer to read the persona (and standard) before reviewing.
* Keep review stages sequential. Parallelize only reviewers within the
  current stage: launch them as multiple `Agent` calls in a single response,
  and wait for all of them before writing the stage report. Uninterrupted mode
  skips human checkpoints, not stage dependencies.

## Other harnesses

EGM upstream ships adapters for Claude Code, Codex, Antigravity, Cursor,
Windsurf, Copilot, and OpenCode, with harness guides also covering omp, Muse,
Claude Cowork, and ChatGPT. Those integrations are documented in the upstream
repository: https://github.com/google/elephant-goldfish-model — not in this
ZCode build.
