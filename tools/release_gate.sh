#!/usr/bin/env bash
# Local release gate: flutter analyze + full flutter test on the exact commit that will be staged.
# Replaces "CI = success" while GitHub Actions does not run (billing); tools/stage_release.sh accepts the
# report it writes (FINNI_RELEASE_GATE=<dir>/release-gate.txt) and checks it against the commit it builds.
#
#   tools/release_gate.sh [OUT_DIR] [-- <extra flutter test args>]
#
# cwd = repo root of a CLEAN worktree at the release commit (the same one stage_release.sh will build).
# OUT_DIR default: ${FINNI_STAGE_ROOT:-stage}/gate-<sha>. Keep it outside the worktree (or in the ignored
# stage/), otherwise the next clean-tree check fails.
# Extra test args (paths, --name) make a PARTIAL run: test_cmd records them and stage_release refuses it.
#
# Writes OUT_DIR/release-gate.txt (key=value, one per line, LF) and OUT_DIR/release-gate.log (full output).
# Exit 0 only if analyze = 0, test = 0 and the tree is still clean afterwards; the report is written either way.
set -uo pipefail

die() { echo "GATE FAILED: $*" >&2; exit 1; }
APP=app/finlit
[ -d "$APP" ] || die "run from the repo root ($APP not found)"
OUT=""; EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --) shift; EXTRA=("$@"); break ;;
    *) [ -z "$OUT" ] || die "usage: release_gate.sh [OUT_DIR] [-- test args]"; OUT="$1"; shift ;;
  esac
done

[ -z "$(git status --porcelain)" ] || die "working tree is not clean"
SHA=$(git rev-parse HEAD)
OUT="${OUT:-${FINNI_STAGE_ROOT:-stage}/gate-$SHA}"
mkdir -p "$OUT" || die "cannot create $OUT"
REPORT="$OUT/release-gate.txt"; LOG="$OUT/release-gate.log"

export JAVA_HOME="${JAVA_HOME:-C:/Program Files/Android/Android Studio/jbr}"
upath() { cygpath -u "$1" 2>/dev/null || echo "$1"; }
export PATH="$(upath "$JAVA_HOME")/bin:$PATH"
FLUTTER_DEFAULT="${LOCALAPPDATA:-C:/Users/${USERNAME:-zd}/AppData/Local}/claude-tools/flutter/bin"
command -v flutter >/dev/null 2>&1 || { [ -d "$FLUTTER_DEFAULT" ] && export PATH="$(upath "$FLUTTER_DEFAULT"):$PATH"; }
command -v flutter >/dev/null 2>&1 || die "flutter not on PATH"

STARTED=$(date '+%Y-%m-%dT%H:%M:%S%z')
FLUTTER_V=$(flutter --version 2>&1 | tr -d '\r' | head -1)
TEST_CMD="flutter test${EXTRA[*]:+ ${EXTRA[*]}}"
{
  echo "== commit $SHA"
  echo "== started $STARTED"
  echo "== $FLUTTER_V"
} > "$LOG"

echo "== flutter pub get" >> "$LOG"
( cd "$APP" && flutter pub get ) 2>&1 | tr -d '\r' >> "$LOG"
echo "== flutter analyze" | tee -a "$LOG"
( cd "$APP" && flutter analyze ) 2>&1 | tr -d '\r' | tee -a "$LOG"
AE=${PIPESTATUS[0]}
echo "== analyze exit $AE" | tee -a "$LOG"
echo "== $TEST_CMD --reporter expanded" | tee -a "$LOG"
( cd "$APP" && flutter test --reporter expanded "${EXTRA[@]}" ) 2>&1 | tr -d '\r' | tee -a "$LOG"
TE=${PIPESTATUS[0]}
echo "== test exit $TE" | tee -a "$LOG"
FINISHED=$(date '+%Y-%m-%dT%H:%M:%S%z')
echo "== finished $FINISHED" >> "$LOG"

# Summary line of the expanded reporter: "00:45 +1986: All tests passed!" / "+1980 ~2 -6: Some tests failed."
SUMMARY=$(grep -E '^[0-9:]+ \+[0-9]+( ~[0-9]+)?( -[0-9]+)?: (All tests passed!|Some tests failed\.)' "$LOG" | tail -1)
PASSED=$(sed -nE 's/^[0-9:]+ \+([0-9]+).*/\1/p' <<<"$SUMMARY"); PASSED=${PASSED:-0}
FAILED=$(sed -nE 's/^[0-9:]+ \+[0-9]+( ~[0-9]+)? -([0-9]+):.*/\2/p' <<<"$SUMMARY"); FAILED=${FAILED:-0}
TREE=clean; [ -z "$(git status --porcelain)" ] || TREE=dirty

{
  echo "gate=local"
  echo "commit=$SHA"
  echo "tree=$TREE"
  echo "flutter=$FLUTTER_V"
  echo "analyze_cmd=flutter analyze"
  echo "analyze_exit=$AE"
  echo "test_cmd=$TEST_CMD"
  echo "test_exit=$TE"
  echo "tests_passed=$PASSED"
  echo "tests_failed=$FAILED"
  echo "started=$STARTED"
  echo "finished=$FINISHED"
  echo "log=release-gate.log"
  echo "log_sha256=$(sha256sum "$LOG" | cut -d' ' -f1)"
  echo "note=CI не запускался из-за биллинга GitHub, гейт локальный"
} > "$REPORT"

cat "$REPORT"
if [ "$AE" = 0 ] && [ "$TE" = 0 ] && [ "$TREE" = clean ] && [ "$PASSED" -gt 0 ]; then
  if [ ${#EXTRA[@]} -gt 0 ]; then
    echo "GATE OK (PARTIAL run: stage_release.sh will refuse this report): $REPORT"
  else
    echo "GATE OK: $REPORT"
  fi
else
  echo "GATE FAILED: analyze=$AE test=$TE tree=$TREE passed=$PASSED (report kept: $REPORT)" >&2
  exit 1
fi
