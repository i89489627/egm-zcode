#!/usr/bin/env bash
# Sync the EGM ZCode adapter with upstream google/elephant-goldfish-model.
#
# Usage:
#   ./sync-from-upstream.sh            # report upstream changes (no writes)
#   ./sync-from-upstream.sh --apply    # apply upstream + re-apply adapter patches + verify
#   ./sync-from-upstream.sh --verify   # run verification greps only (no network)
#
# Requires a one-time: git remote add upstream https://github.com/google/elephant-goldfish-model
# After --apply: review `git diff`, fix any ATTENTION warnings, update
# egm/UPSTREAM.md, bump egm/.zcode-plugin/plugin.json version, commit, tag.
#
# Sandbox/test override: EGM_ROOT=<dir> redirects all plugin-tree operations
# (used by tests/test-sync.sh); network operations always run in this repo.
set -euo pipefail
REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "$0")" && pwd)}"   # override lets mutation tests root the mutant at this repo
EGM_ROOT="${EGM_ROOT:-$REPO_ROOT/egm}"
MODE="${1:-report}"
REF="${SYNC_REF:-upstream/main}"   # tests pin upstream-main-20261204-egm / upstream-main-20261204 (main snapshot pair)

# Adapter patch set (v0.3.2). Matches are \r?-tolerant; replacements emit LF.
# All git operations are pinned to this repo via -C "$REPO_ROOT" so the script
# works from any CWD and can never fetch/write against a foreign clone.

verify() {
  local fail=0 missing count
  missing="$(grep -L 'docs/zcode.md' "$EGM_ROOT"/skills/*/SKILL.md || true)"
  if [ -n "$missing" ]; then
    echo "ATTENTION: ZCode header missing in:"; echo "$missing"; fail=1
  fi
  count="$(ls "$EGM_ROOT"/skills/*/SKILL.md 2>/dev/null | wc -l)"
  echo "skill files: $count"
  grep -q 'ZCode: `Agent`' "$EGM_ROOT/resources/execution_instructions.md" || {
    echo "ATTENTION: ZCode missing in subagent map"; fail=1; }
  if grep -rq 'gemini' "$EGM_ROOT"/skills/*/SKILL.md "$EGM_ROOT"/resources/*.md; then
    echo "ATTENTION: upstream fallback paths reappeared"; fail=1
  fi
  if grep -rq 'npx prettier' "$EGM_ROOT/skills"; then
    echo "ATTENTION: npx prettier reappeared"; fail=1
  fi
  if grep -q '<!--' "$EGM_ROOT/skills/egm-draft/references/design_doc.md"; then
    echo "ATTENTION: template comments reappeared"; fail=1
  fi
  return $fail
}

if [ "$MODE" = "--verify" ]; then
  if verify; then echo "VERIFY OK"; exit 0; else echo "VERIFY FAILED"; exit 1; fi
fi

git -C "$REPO_ROOT" remote get-url upstream >/dev/null 2>&1 || {
  echo "ERROR: no git remote named 'upstream'." >&2
  echo "  git -C $REPO_ROOT remote add upstream https://github.com/google/elephant-goldfish-model" >&2
  exit 1
}
git -C "$REPO_ROOT" fetch upstream
UP_SHA="$(git -C "$REPO_ROOT" rev-parse "$REF")"
# Tripwire: this repo's own release tags (v0.2.0 and later) collide with
# upstream tag names (both repos use vX.Y.Z). A SYNC_REF resolving to any
# commit inside this repo's history would silently "sync" the tree to an
# older build - block it regardless of which namespace caused it.
if git -C "$REPO_ROOT" merge-base --is-ancestor "$UP_SHA" HEAD 2>/dev/null; then
  echo "ERROR: $REF resolves to a commit inside THIS repo's history. Use upstream-* tags, e.g. SYNC_REF=upstream-v0.2.0." >&2
  exit 1
fi
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# Upstream repo has skills/ at root; our own tags (SYNC_REF=upstream-v0.1.1 in
# tests) mirror this repo's egm/ layout. Detect which one $REF uses.
if git -C "$REPO_ROOT" cat-file -e "$REF:egm/skills" 2>/dev/null; then
  ARCH="egm/skills egm/agents egm/resources egm/LICENSE egm/docs/harnesses.md"
  STRIP="--strip-components=1"
else
  ARCH="skills agents resources LICENSE docs/harnesses.md"
  STRIP=""
fi
# -c core.autocrlf=false: extraction is deterministic LF regardless of the
# machine's autocrlf setting (archive otherwise emits CRLF on Windows).
git -C "$REPO_ROOT" -c core.autocrlf=false archive "$REF" $ARCH | tar -x $STRIP -C "$WORK"

echo "=== Upstream $REF ($UP_SHA) vs current build ==="
diff -rq "$WORK/skills"     "$EGM_ROOT/skills"     || true
diff -rq "$WORK/agents"     "$EGM_ROOT/agents"     || true
diff -rq "$WORK/resources"  "$EGM_ROOT/resources"  || true
diff -q   "$WORK/LICENSE"   "$EGM_ROOT/LICENSE"    || true

if [ "$MODE" != "--apply" ]; then
  echo "Report only. Re-run with --apply to sync."
  exit 0
fi

echo "=== Applying upstream content ==="
cp -rf "$WORK/skills/."     "$EGM_ROOT/skills/"
cp -rf "$WORK/agents/."     "$EGM_ROOT/agents/"
cp -rf "$WORK/resources/."  "$EGM_ROOT/resources/"
cp -f  "$WORK/LICENSE"      "$EGM_ROOT/LICENSE"
# docs/: docs/zcode.md and docs/harnesses.md are adapter-authored - never overwritten.

echo "=== Re-applying adapter patches ==="
# P1: ZCode header line in every SKILL.md (v0.2.0 block: Codex-preflight 2 lines + Claude line; single 'first', header + one blank line)
perl -0777 -i -pe 's/In Codex or ChatGPT, apply \[Codex integration\]\(\.\.\/\.\.\/docs\/codex\.md\) preflight\r?\nbefore each phase\. Stop and report if unreadable\.\r?\nIn Claude Code or Cowork, read `\$\{CLAUDE_PLUGIN_ROOT\}\/docs\/claude\.md` first\.\r?\n/When running in ZCode, read [ZCode integration](..\/..\/docs\/zcode.md) (`\$\{CLAUDE_PLUGIN_ROOT\}\/docs\/zcode.md`) first.\n/g' "$EGM_ROOT"/skills/*/SKILL.md
# P2: execution_instructions - drop upstream pathless-fallback bullet
perl -0777 -i -pe 's/\*   \*\*Pathless `<SKILL>` injection\*\*: If the harness injects a skill without its\r?\n    file path, check `~\/\.gemini\/config\/plugins\/egm\/<path>`\.\r?\n//g' "$EGM_ROOT/resources/execution_instructions.md"
# P3: execution_instructions - insert ZCode path bullet after the Claude bullet
perl -0777 -i -pe 's/(`\$\{CLAUDE_PLUGIN_ROOT\}\/<path>`\)\.\r?\n)/$1*   **ZCode**: Read `\${CLAUDE_PLUGIN_ROOT}\/resources\/execution_instructions.md`\n    (or `\${CLAUDE_PLUGIN_ROOT}\/<path>`). ZCode substitutes the same plugin-root\n    token in skill bodies; see [ZCode integration](..\/docs\/zcode.md).\n/' "$EGM_ROOT/resources/execution_instructions.md"
# P4: execution_instructions - add ZCode to the subagent tool map
perl -i -pe 's/Codex: `spawn_agent`\)/Codex: `spawn_agent`; ZCode: `Agent`)/' "$EGM_ROOT/resources/execution_instructions.md"
# P5: execution_instructions - general-purpose dispatch paragraph for ZCode
perl -0777 -i -pe 's/(file first\.)( Pass prompts verbatim)/$1 In ZCode, named subagent types from plugins are registered, but their\nfresh-context isolation is not verified for this build, so always use the\ngeneral-purpose dispatch: pass the reviewer the\nresolved absolute path of its persona file (`agents\/<file>.md`) and tell it to\nread that persona first. Dispatch reviewers directly from the main context\n(see [ZCode integration](..\/docs\/zcode.md)); use `egm-synthesizer` only if you\nhave verified nesting works in your environment.$2/' "$EGM_ROOT/resources/execution_instructions.md"
# P6: egm-review / egm-bootstrap - pathless fallback mention -> ZCode
perl -0777 -i -pe 's/\(Claude Code: `\$\{CLAUDE_PLUGIN_ROOT\}\/resources\/execution_instructions\.md`; pathless `<SKILL>`: `~\/\.gemini\/config\/plugins\/egm\/resources\/execution_instructions\.md`\)/(ZCode: `\$\{CLAUDE_PLUGIN_ROOT\}\/resources\/execution_instructions.md`)/g' "$EGM_ROOT/skills/egm-review/SKILL.md" "$EGM_ROOT/skills/egm-bootstrap/SKILL.md"
# P7: egm-bootstrap - drop unpinned npx prettier
perl -0777 -i -pe "s/optionally invoke a configured repo formatter like \`npx prettier --write\`/optionally run the repository's configured formatter/g" "$EGM_ROOT/skills/egm-bootstrap/SKILL.md"
# P8: egm-draft template - HTML comments -> visible quotes
perl -0777 -i -pe 's{<!--\s*(.*?)\s*-->}{ my $t = $1; $t =~ s/\s*\r?\n\s*/ "\n > " /ge; " > $t\n" }ges' "$EGM_ROOT/skills/egm-draft/references/design_doc.md"
# P9: prune QA fixtures and foreign-harness configs
find "$EGM_ROOT/skills" -name "test_scenarios.yaml" -delete
find "$EGM_ROOT/skills" -path "*agents/openai.yaml" -delete
find "$EGM_ROOT/skills" -type d -name agents -empty -delete 2>/dev/null || true

echo "=== Verification ==="
FAIL=0
if ! verify; then FAIL=1; fi

echo "=== Next steps ==="
echo "1. git diff - review; fix ATTENTION lines if any (upstream may have rewritten patched files)"
echo "2. Update egm/UPSTREAM.md (new SHA $UP_SHA, today's date)"
echo "3. Bump egm/.zcode-plugin/plugin.json version + marketplace.json entry"
echo "4. Commit, tag, Refresh the plugin in the ZCode UI"
exit $FAIL
