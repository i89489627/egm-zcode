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
# (baseline unpack kept for reference/debug; repro and tamper tests build
# their own sandboxes below)
mkdir -p "$SCRATCH/sandbox"
git -C "$REPO" archive upstream-v0.1.1 | tar -x -C "$SCRATCH/sandbox"

# --- T1 + T3: reproduction from BOTH layout branches ---
# Both branches must byte-exactly reproduce the shipped tree at ORACLE_REF
# (default HEAD). T1 pins the egm/-layout mirror tag; T3 exercises the
# root-layout branch (the production default path) with the upstream snapshot
# tag. The pair pins the audited upstream main snapshot (2026-12-04, c01b71c8;
# shipped scope identical to v0.2.0). Re-pin BOTH to the next -egm/upstream-*
# pair when syncing a newer upstream snapshot or release.
run_repro() { # $1=label $2=SYNC_REF value
  local label="$1"
  local ref="$2"
  local sf="$SCRATCH/sandbox-$label"
  local before=$fails
  mkdir -p "$sf"
  git -C "$REPO" archive upstream-v0.1.1 | tar -x -C "$sf"
  if ! EGM_ROOT="$sf/egm" SYNC_REF="$ref" bash "$SYNC_SCRIPT" --apply > "$SCRATCH/apply-$label.log" 2>&1; then
    echo "FAIL [$label]: --apply exited non-zero"; sed -n '1,50p' "$SCRATCH/apply-$label.log"
    fails=$((fails+1)); return
  fi
  while IFS= read -r f; do
    rel="${f#egm/}"
    if [ ! -f "$sf/egm/$rel" ]; then
      echo "FAIL [$label]: missing in sandbox: $f"; fails=$((fails+1)); continue
    fi
    git -C "$REPO" show "$ORACLE_REF:$f" > "$SCRATCH/oracle.tmp"
    tr -d '\r' < "$sf/egm/$rel" > "$SCRATCH/sandbox.norm"
    if ! cmp -s "$SCRATCH/oracle.tmp" "$SCRATCH/sandbox.norm"; then
      echo "FAIL [$label]: differs from oracle: $f"
      diff "$SCRATCH/oracle.tmp" "$SCRATCH/sandbox.norm" | head -8
      fails=$((fails+1))
    fi
  done < <(git -C "$REPO" ls-tree -r --name-only "$ORACLE_REF" -- egm/skills egm/agents egm/resources egm/LICENSE)
  git -C "$REPO" ls-tree -r --name-only "$ORACLE_REF" -- egm/skills egm/agents egm/resources egm/LICENSE | sed 's|^egm/||' | sort > "$SCRATCH/oracle.list"
  (cd "$sf" && find egm/skills egm/agents egm/resources -type f | sed 's|^egm/||' | sort) > "$SCRATCH/sandbox.list"
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    echo "FAIL [$label]: extra file in sandbox: egm/$rel"; fails=$((fails+1))
  done < <(comm -13 "$SCRATCH/oracle.list" "$SCRATCH/sandbox.list")
  if [ "$fails" -eq "$before" ]; then echo "ok [$label]: reproduction byte-exact vs $ORACLE_REF"; fi
}
run_repro "T1-egm-layout" "upstream-main-20261204-egm"
run_repro "T3-root-layout" "upstream-main-20261204"
[ "$fails" -eq 0 ] && echo "ok: T1 reproduction (byte-exact vs $ORACLE_REF)"

# --- S0: static structure asserts ---
grep -q 'trap .rm -rf "\$WORK". EXIT' "$SYNC_SCRIPT" || {
  echo "FAIL: no cleanup trap"; fails=$((fails+1)); }
grep -q 'remote get-url upstream' "$SYNC_SCRIPT" || {
  echo "FAIL: no upstream remote guard"; fails=$((fails+1)); }
grep -q 'EGM_ROOT:-\$REPO_ROOT/egm' "$SYNC_SCRIPT" || {
  echo "FAIL: no EGM_ROOT sandbox override"; fails=$((fails+1)); }
grep -q 'merge-base --is-ancestor' "$SYNC_SCRIPT" || {
  echo "FAIL: no ancestor tripwire"; fails=$((fails+1)); }
if SYNC_REF=v0.2.3 bash "$SYNC_SCRIPT" >/dev/null 2>&1; then
  echo "FAIL: ancestor SYNC_REF (v0.2.3) did not trip"; fails=$((fails+1))
else
  echo "ok: tripwire trips on v0.2.3"
fi
if grep -F 'first.\r\n' "$SYNC_SCRIPT"; then
  echo "FAIL: header patch emits CRLF into LF content"; fails=$((fails+1)); fi
[ "$fails" -eq 0 ] && echo "ok: S0 static asserts"

# --- T2: tamper detection (against the SYNCED tree) ---
# Pristine upstream must NOT verify clean (it lacks adapter patches); the
# freshly synced T1 tree MUST verify clean before any tamper is applied.
SYNCED="$SCRATCH/sandbox-T1-egm-layout/egm"
if EGM_ROOT="$SYNCED" bash "$SYNC_SCRIPT" --verify >/dev/null 2>&1; then
  : # clean baseline confirmed
else
  echo "FAIL: --verify not clean on freshly synced tree (T2 base broken)"; fails=$((fails+1))
fi
tamper_verify() { # $1 = perl expr applied in sandbox, $2 = rel path under egm/, $3 = label
  rm -rf "$SCRATCH/tamper"
  cp -r "$SCRATCH/sandbox-T1-egm-layout" "$SCRATCH/tamper"
  perl -0777 -i -pe "$1" "$SCRATCH/tamper/egm/$2" 2>/dev/null || perl -i -pe "$1" "$SCRATCH/tamper/egm/$2"
  if EGM_ROOT="$SCRATCH/tamper/egm" bash "$SYNC_SCRIPT" --verify >/dev/null 2>&1; then
    echo "FAIL: verify missed tamper: $3"; fails=$((fails+1))
  else
    echo "ok: tamper caught: $3"
  fi
}
tamper_verify 's/When running in ZCode, read \[ZCode integration\].*first\.\n//' \
  skills/egm-lite/SKILL.md "stripped ZCode header"
tamper_verify 's/; ZCode: `Agent`//' \
  resources/execution_instructions.md "reverted subagent map"

# --- T4: egm-tools regen mirrors must reproduce the oracle from pristine upstream ---
while IFS='|' read -r rel tool; do
  [ -n "$rel" ] || continue
  git -C "$REPO" show "upstream-main-20261204:$rel" > "$SCRATCH/t4.in"
  if perl "$REPO/egm-tools/$tool" "$SCRATCH/t4.in" "$SCRATCH/t4.out" >/dev/null 2>&1 \
     && git -C "$REPO" show "$ORACLE_REF:egm/$rel" > "$SCRATCH/oracle.tmp" \
     && cmp -s "$SCRATCH/oracle.tmp" "$SCRATCH/t4.out"; then
    echo "ok [T4]: $tool"
  else
    echo "FAIL [T4]: $tool output differs from egm/$rel"; fails=$((fails+1))
  fi
done <<'T4LIST'
resources/execution_instructions.md|regen_execution_instructions.pl
skills/egm-draft/references/design_doc.md|regen_design_doc.pl
T4LIST

if [ "$fails" -eq 0 ]; then echo "ALL TESTS PASSED"; else echo "$fails test failure(s)"; fi
exit $fails
