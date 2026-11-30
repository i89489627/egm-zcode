#!/usr/bin/env bash
# Tests for sync-from-upstream.sh (run from anywhere):
#   T1 reproduction: --apply on pristine upstream must byte-exactly reproduce
#      the committed synced paths (git index content, LF) at ORACLE_REF (default HEAD).
#   T2 tamper: post-apply damage must be caught by --verify.
#   S0 static: cleanup trap and upstream remote guard present in the script.
# Env overrides (used by tests/mutate.sh): SYNC_SCRIPT, ORACLE_REF.
set -uo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SYNC_SCRIPT="${SYNC_SCRIPT:-$REPO/sync-from-upstream.sh}"
ORACLE_REF="${ORACLE_REF:-HEAD}"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
fails=0

# --- sandbox from pristine upstream base ---
mkdir -p "$SCRATCH/sandbox"
git -C "$REPO" archive upstream-v0.1.1 | tar -x -C "$SCRATCH/sandbox"

# --- T1: reproduction (SYNC_REF pinned by export below for determinism) ---
export SYNC_REF="upstream-v0.1.1"
if ! EGM_ROOT="$SCRATCH/sandbox/egm" bash "$SYNC_SCRIPT" --apply > "$SCRATCH/apply.log" 2>&1; then
  echo "FAIL: --apply exited non-zero"; sed -n '1,50p' "$SCRATCH/apply.log"; exit 1
fi
while IFS= read -r f; do
  rel="${f#egm/}"
  if [ ! -f "$SCRATCH/sandbox/egm/$rel" ]; then
    echo "FAIL: missing in sandbox: $f"; fails=$((fails+1)); continue
  fi
  git -C "$REPO" show "$ORACLE_REF:$f" > "$SCRATCH/oracle.tmp"
  tr -d '\r' < "$SCRATCH/sandbox/egm/$rel" > "$SCRATCH/sandbox.norm"
  if ! cmp -s "$SCRATCH/oracle.tmp" "$SCRATCH/sandbox.norm"; then
    echo "FAIL: differs from oracle: $f"
    diff "$SCRATCH/oracle.tmp" "$SCRATCH/sandbox.norm" | head -8
    fails=$((fails+1))
  fi
done < <(git -C "$REPO" ls-tree -r --name-only "$ORACLE_REF" -- egm/skills egm/agents egm/resources egm/LICENSE)
git -C "$REPO" ls-tree -r --name-only "$ORACLE_REF" -- egm/skills egm/agents egm/resources egm/LICENSE | sed 's|^egm/||' | sort > "$SCRATCH/oracle.list"
(cd "$SCRATCH/sandbox" && find egm/skills egm/agents egm/resources -type f | sed 's|^egm/||' | sort) > "$SCRATCH/sandbox.list"
while IFS= read -r rel; do
  [ -n "$rel" ] || continue
  echo "FAIL: extra file in sandbox: egm/$rel"; fails=$((fails+1))
done < <(comm -13 "$SCRATCH/oracle.list" "$SCRATCH/sandbox.list")
[ "$fails" -eq 0 ] && echo "ok: T1 reproduction (byte-exact vs $ORACLE_REF)"

# --- S0: static structure asserts ---
grep -q 'trap .rm -rf "\$WORK". EXIT' "$SYNC_SCRIPT" || {
  echo "FAIL: no cleanup trap"; fails=$((fails+1)); }
grep -q 'git remote get-url upstream' "$SYNC_SCRIPT" || {
  echo "FAIL: no upstream remote guard"; fails=$((fails+1)); }
grep -q 'EGM_ROOT:-\$REPO_ROOT/egm' "$SYNC_SCRIPT" || {
  echo "FAIL: no EGM_ROOT sandbox override"; fails=$((fails+1)); }
if grep -F 'first.\r\n' "$SYNC_SCRIPT"; then
  echo "FAIL: header patch emits CRLF into LF content"; fails=$((fails+1)); fi
[ "$fails" -eq 0 ] && echo "ok: S0 static asserts"

# --- T2: tamper detection ---
tamper_verify() { # $1 = perl expr applied in sandbox, $2 = label
  rm -rf "$SCRATCH/tamper"
  cp -r "$SCRATCH/sandbox" "$SCRATCH/tamper"
  perl -0777 -i -pe "$1" "$SCRATCH/tamper/$2" 2>/dev/null || perl -i -pe "$1" "$SCRATCH/tamper/$2"
  if EGM_ROOT="$SCRATCH/tamper/egm" bash "$SYNC_SCRIPT" --verify >/dev/null 2>&1; then
    echo "FAIL: verify missed tamper: $3"; fails=$((fails+1))
  else
    echo "ok: tamper caught: $3"
  fi
}
tamper_verify 's/When running in ZCode, read \[ZCode integration\].*first\.\n//' \
  egm/skills/egm-lite/SKILL.md "stripped ZCode header"
tamper_verify 's/; ZCode: `Agent`//' \
  egm/resources/execution_instructions.md "reverted subagent map"

if [ "$fails" -eq 0 ]; then echo "ALL TESTS PASSED"; else echo "$fails test failure(s)"; fi
exit $fails
