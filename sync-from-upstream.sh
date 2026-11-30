#!/usr/bin/env bash
# Sync the EGM ZCode adapter with upstream google/elephant-goldfish-model.
#
# Usage:
#   ./sync-from-upstream.sh            # report upstream changes (no writes)
#   ./sync-from-upstream.sh --apply    # apply upstream + re-apply adapter patches
#
# After --apply: review `git diff`, fix any ATTENTION warnings, update
# egm/UPSTREAM.md, bump egm/.zcode-plugin/plugin.json version, commit, tag.
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:-report}"
REF="upstream/main"

git fetch upstream
UP_SHA="$(git rev-parse "$REF")"
WORK="$(mktemp -d)"
git archive "$REF" skills agents resources LICENSE docs/harnesses.md | tar -x -C "$WORK"

echo "=== Upstream $REF ($UP_SHA) vs current build ==="
diff -rq "$WORK/skills"   egm/skills   || true
diff -rq "$WORK/agents"   egm/agents   || true
diff -rq "$WORK/resources" egm/resources || true
diff -q   "$WORK/LICENSE" egm/LICENSE  || true

if [ "$MODE" != "--apply" ]; then
  echo "Report only. Re-run with --apply to sync."
  exit 0
fi

echo "=== Applying upstream content ==="
cp -rf "$WORK/skills/."     egm/skills/
cp -rf "$WORK/agents/."     egm/agents/
cp -rf "$WORK/resources/."  egm/resources/
cp -f  "$WORK/LICENSE"      egm/LICENSE
# docs/: docs/zcode.md and docs/harnesses.md are adapter-authored - never overwritten.

echo "=== Re-applying adapter patches ==="
# 1. ZCode header line in every SKILL.md
perl -0777 -i -pe 's/When running in Codex or ChatGPT Work, first read \[Codex integration\]\(\.\.\/\.\.\/docs\/codex\.md\)\.\r?\nIn Claude Code or Cowork, read `\$\{CLAUDE_PLUGIN_ROOT\}\/docs\/claude\.md` first\./When running in ZCode, first read [ZCode integration](..\/..\/docs\/zcode.md) (`\$\{CLAUDE_PLUGIN_ROOT\}\/docs\/zcode.md`) first.\r\n/g' egm/skills/*/SKILL.md
# 2. execution_instructions.md: drop pathless fallback, add ZCode to subagent map and path bullets
perl -0777 -i -pe 's/\*   \*\*Pathless `<SKILL>` injection\*\*: If the harness injects a skill without its\r?\n    file path, check `~\/\.gemini\/config\/plugins\/egm\/<path>`\.\r?\n//g' egm/resources/execution_instructions.md
perl -0777 -i -pe 's/\(Antigravity: `invoke_subagent`;\s*Claude Code: `Agent`; Codex: `spawn_agent`\)/(Antigravity: `invoke_subagent`; Claude Code: `Agent`; Codex: `spawn_agent`; ZCode: `Agent`)/gs' egm/resources/execution_instructions.md
perl -0777 -i -pe 's/(\*   \*\*Claude Code and Cowork\*\*: Read\s*`\$\{CLAUDE_PLUGIN_ROOT\}\/resources\/execution_instructions\.md` \(or\s*`\$\{CLAUDE_PLUGIN_ROOT\}\/<path>`\)\.)/$1\r\n*   **ZCode**: Read `${CLAUDE_PLUGIN_ROOT}\/resources\/execution_instructions.md`\r\n    (or `${CLAUDE_PLUGIN_ROOT}\/<path>`); see [ZCode integration](..\/docs\/zcode.md)./gs' egm/resources/execution_instructions.md
# 3. egm-review / egm-bootstrap: pathless fallback mention -> ZCode
perl -0777 -i -pe 's/\(Claude Code: `\$\{CLAUDE_PLUGIN_ROOT\}\/resources\/execution_instructions\.md`; pathless `<SKILL>`: `~\/\.gemini\/config\/plugins\/egm\/resources\/execution_instructions\.md`\)/(ZCode: `\$\{CLAUDE_PLUGIN_ROOT\}\/resources\/execution_instructions.md`)/g' egm/skills/egm-review/SKILL.md egm/skills/egm-bootstrap/SKILL.md
# 4. egm-bootstrap: drop unpinned npx prettier
perl -0777 -i -pe "s/optionally invoke a configured repo formatter like \`npx prettier --write\`/optionally run the repository's configured formatter/g" egm/skills/egm-bootstrap/SKILL.md
# 5. egm-draft template: HTML comments -> visible quotes
perl -0777 -i -pe 's{<!--\s*(.*?)\s*-->}{ my $t = $1; $t =~ s/\s*\r?\n\s*/ "\r\n > " /ge; " > $t\r\n" }ges' egm/skills/egm-draft/references/design_doc.md
# 6. Prune QA fixtures and foreign-harness configs
find egm/skills -name "test_scenarios.yaml" -delete
find egm/skills -path "*agents/openai.yaml" -delete
find egm/skills -type d -name agents -empty -delete 2>/dev/null || true

echo "=== Verification ==="
FAIL=0
grep -lq "docs/zcode.md" egm/skills/*/SKILL.md && echo "OK: ZCode headers" || { echo "ATTENTION: ZCode headers missing in some SKILL.md"; FAIL=1; }
grep -q "ZCode: \`Agent\`" egm/resources/execution_instructions.md && echo "OK: subagent map" || { echo "ATTENTION: ZCode missing in subagent map"; FAIL=1; }
grep -rq "gemini" egm/skills/*/SKILL.md egm/resources/*.md && { echo "ATTENTION: upstream fallback paths reappeared"; FAIL=1; } || echo "OK: no pathless fallbacks"
grep -rq "npx prettier" egm/skills && { echo "ATTENTION: npx prettier reappeared"; FAIL=1; } || echo "OK: no unpinned npx"
grep -rq "<\!--" egm/skills/egm-draft/references/design_doc.md && { echo "ATTENTION: template comments reappeared"; FAIL=1; } || echo "OK: template quotes"

echo "=== Next steps ==="
echo "1. git diff - review; fix ATTENTION lines if any (upstream may have rewritten patched files)"
echo "2. Update egm/UPSTREAM.md (new SHA $UP_SHA, today's date)"
echo "3. Bump egm/.zcode-plugin/plugin.json version + marketplace.json entry"
echo "4. Commit, tag, Refresh the plugin in the ZCode UI"
exit $FAIL
