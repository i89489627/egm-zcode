#!/usr/bin/env bash
# Mutation testing for sync-from-upstream.sh (literal FROM->TO edits).
# Each mutant MUST be killed by tests/test-sync.sh; a survivor = test gap.
set -uo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

cat > "$SCRATCH/apply_mut.pl" <<'PLEOF'
use strict; use warnings;
my ($file, $from, $to, $out) = @ARGV;
local $/;
open my $in, '<', $file or die "open: $!";
my $s = <$in>; close $in;
my $i = index($s, $from);
die "FROM not found in script\n" if $i < 0;
substr($s, $i, length $from) = $to;
open my $o, '>', $out or die "write: $!";
print $o $s; close $o;
PLEOF

MUTLIST="$SCRATCH/mutants.txt"
cat > "$MUTLIST" <<'EOF'
M01_header_link_typo	](..\/..\/docs\/zcode.md) (	](../xx\/docs\/zcode.md) (
M02_bullet_sentence	ZCode substitutes the same plugin-root	ZCode substitutes the same plugin-rot
M03_dispatch_paragraph	In ZCode, plugins cannot register named subagent	In ZCode, plugins cannot register named subagentXX
M04_subagent_map	; ZCode: `Agent`)	)
M05_pathless_pattern	: If the harness injects	: XX the harness injects
M06_mention_pattern	pathless `<SKILL>`: `~\/\.gemini\/config\/plugins\/egm\/resources	pathless `<SKILL>`: `~\/xx\/config\/plugins\/egm\/resources
M07_npx_pattern	optionally invoke a configured repo formatter like	optionally invoke a configured repo formatter LIKE
M08_comment_convert	s{<!--	s{xx
M09_prune_skip	find "$EGM_ROOT/skills" -name "test_scenarios.yaml" -delete	: # skipped
M10_verify_header_weak	missing="$(grep -L 'docs/zcode.md' "$EGM_ROOT"/skills/*/SKILL.md || true)"	missing=""
M11_verify_map_weak	grep -q 'ZCode: `Agent`'	grep -q 'zzz'
M12_eol_crlf_emit	) first.\n/g'	) first.\r\n/g'
M13_no_trap	trap 'rm -rf "$WORK"' EXIT	: # no trap
M14_no_remote_guard	remote get-url upstream >/dev/null 2>&1	status >/dev/null 2>&1
M15_layout_detect_flip	if git -C "$REPO_ROOT" cat-file -e "$REF:egm/skills" 2>/dev/null; then	if false; then
EOF

total=0; killed=0; invalid=0
while IFS=$'\t' read -r name from to; do
  [ -n "$name" ] || continue
  if ! perl "$SCRATCH/apply_mut.pl" "$REPO/sync-from-upstream.sh" "$from" "$to" "$SCRATCH/mutant.sh" 2> "$SCRATCH/muterr"; then
    echo "INVALID (FROM not found): $name - $(cat "$SCRATCH/muterr")"; invalid=$((invalid+1)); total=$((total+1)); continue
  fi
  total=$((total+1))
  if SYNC_SCRIPT="$SCRATCH/mutant.sh" bash "$REPO/tests/test-sync.sh" > "$SCRATCH/last.log" 2>&1; then
    echo "SURVIVED: $name"
  else
    echo "killed: $name"; killed=$((killed+1))
  fi
done < "$MUTLIST"
echo "=== $killed killed / $total mutants ($invalid invalid) ==="
if [ "$killed" -eq "$total" ]; then echo "MUTATION SUITE PASSED"; else echo "MUTATION SUITE FAILED"; exit 1; fi
