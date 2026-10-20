#!/usr/bin/env bash
# Local half of the 19.10 release: build and stage everything that goes to the three links,
# without uploading anything. Server part (/demo/, /eksperty/files/, public repo) is separate.
#
#   tools/stage_release.sh [REF]            # build + stage (REF: branch or commit, default trial/rc-7d)
#   tools/stage_release.sh --check DIR      # re-check an already staged stage/<sha>/ folder
#
# Build mode (cwd = repo root of a worktree whose HEAD is REF; the script itself may live elsewhere):
#   1. Release key first: app/finlit/android/key.properties, or $FINNI_KEY_PROPERTIES copied in for the
#      build and removed afterwards (trap). No key -> stop: without it Gradle silently signs with the debug key.
#   2. HEAD == REF, tree clean, and a green gate for exactly that commit, one of:
#      - local gate (CI does not run: GitHub billing): FINNI_RELEASE_GATE=<dir>/release-gate.txt written by
#        tools/release_gate.sh - commit = the one being built, analyze exit 0, full `flutter test` exit 0,
#        >0 tests, log next to it with the sha256 the report names. Set -> it must pass, no fallback to CI.
#      - FINNI_RELEASE_GATE unset: CI (ci.yml) on that commit = success (gh run list).
#   3. Web: flutter build web --release --base-href /demo/ ; index.html must carry <base href="/demo/">.
#   4. APK: universal + arm64 (split-per-abi), JAVA_HOME = Android Studio jbr, kotlin.incremental=false
#      (project on E:, pub cache on C: - incremental Kotlin cache breaks across drives).
#      Every build gets --dart-define=BUILD_SHA=<7 hex> (the "Сборка ..." line, = finni.apk.build).
#   5. Signature: every signer of every APK must be the team certificate (DN and SHA-256 pin);
#      app/finlit/tool/check_manifest.sh: package, minSdk 26, not debuggable, no extra permissions,
#      versionCode >= 6 (0.1.5+6: installs as an update over 0.1.4+5, 0.1.3+4, 0.1.2+3, 0.1.0+2 and the 29.09 build, versionCode 1).
#   6. $FINNI_STAGE_ROOT/<sha>/ (default ./stage):
#        demo/                         web build for https://.../demo/
#        demo.sha256sums               sha256 of every file under demo/ (sha256sum -c format)
#        eksperty/files/finni.apk, finni-arm64-v8a.apk, *.apk.sha256
#        eksperty/files/finni.apk.build  7-hex short hash of the build commit (as on the server since 29.09)
#        manifest.tsv                  name, bytes, sha256, signer, commit
#        release-gate.txt (+ its log)  the gate this build passed (gate=local copy, or gate=ci with the run id)
#      Then runs --check on it.
# Secrets are never printed: only the certificate DN and its SHA-256 (both public).
set -euo pipefail

SIGNER_DN='CN=LCT 2026 Team, OU=H004, O=lct2026-finlit, L=Moscow, C=RU'
# Public fingerprint of the team release certificate (apksigner "certificate SHA-256 digest").
CERT_SHA256="${FINNI_CERT_SHA256:-099fdbcde3427509fb1817dcebbd3925b5bee55045e4a3dfe9df422d529c2c6b}"
APKS='finni.apk finni-arm64-v8a.apk'
BUILD_FILE=finni.apk.build
# Everything eksperty/files/ must hold, nothing more (C-sorted, space-joined).
FILES_EXACT=$(printf '%s\n' $APKS $(printf '%s.sha256 ' $APKS) $BUILD_FILE | LC_ALL=C sort | tr '\n' ' ')
APP=app/finlit
JBR_DEFAULT='C:/Program Files/Android/Android Studio/jbr'
SDK_DEFAULT="${LOCALAPPDATA:-C:/Users/${USERNAME:-zd}/AppData/Local}/Android/Sdk"
FLUTTER_DEFAULT="${LOCALAPPDATA:-C:/Users/${USERNAME:-zd}/AppData/Local}/claude-tools/flutter/bin"

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOOL_DIR="${FINNI_TOOL_DIR:-$HERE/../app/finlit/tool}"   # check_manifest.sh, check_size.sh
GATE_NAME=release-gate.txt

die() { echo "STAGE FAILED: $*" >&2; exit 1; }

# apksigner needs a JVM in --check mode too (without it every verify fails for the wrong reason).
export JAVA_HOME="${JAVA_HOME:-$JBR_DEFAULT}"
upath() { cygpath -u "$1" 2>/dev/null || echo "$1"; }  # "C:/x" in PATH would split at the colon
export PATH="$(upath "$JAVA_HOME")/bin:$PATH"
command -v flutter >/dev/null 2>&1 || { [ -d "$FLUTTER_DEFAULT" ] && export PATH="$(upath "$FLUTTER_DEFAULT"):$PATH"; }

apksigner() {
  local bt
  bt=$(ls -d "${ANDROID_SDK_ROOT:-$SDK_DEFAULT}"/build-tools/*/ 2>/dev/null | sort -V | tail -1)
  [ -n "$bt" ] || die "apksigner not found (Android SDK build-tools)"
  if [ -f "$bt/apksigner.bat" ]; then "$bt/apksigner.bat" "$@"; else "$bt/apksigner" "$@"; fi
}

check_apk_signer() {  # $1 apk -> prints DN; fails unless every signer is the team certificate
  local out n_dn n_ok n_sha n_sha_ok
  out=$(apksigner verify --print-certs "$1" 2>&1) || die "apksigner verify failed: $1"
  n_dn=$(printf '%s\n' "$out" | grep -c 'certificate DN: ' || true)
  n_ok=$(printf '%s\n' "$out" | grep -cF "certificate DN: $SIGNER_DN" || true)
  n_sha=$(printf '%s\n' "$out" | grep -c 'certificate SHA-256 digest: ' || true)
  n_sha_ok=$(printf '%s\n' "$out" | grep -c "certificate SHA-256 digest: $CERT_SHA256\$" || true)
  [ "$n_dn" -gt 0 ] && [ "$n_dn" = "$n_ok" ] \
    || die "$1 is not signed by '$SIGNER_DN' (debug key?): $(printf '%s\n' "$out" | grep -m1 'certificate DN' | sed 's/.*DN: //')"
  [ "$n_sha" = "$n_dn" ] && [ "$n_sha" = "$n_sha_ok" ] \
    || die "$1: certificate SHA-256 is not the team key $CERT_SHA256 (same DN, other key?)"
  echo "$SIGNER_DN"
}

check_web() {  # $1 demo dir
  [ -f "$1/index.html" ] || die "no $1/index.html"
  grep -q '<base href="/demo/">' "$1/index.html" || die "$1/index.html: base href is not /demo/ (assets would 404 under /demo/)"
  [ -f "$1/main.dart.js" ] || die "no $1/main.dart.js (incomplete web build)"
}

hash_tree() {  # $1 dir -> sha256sum lines "<hash>  ./path", sorted, text-mode marker
  ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ) | sed 's/^\([0-9a-f]\{64\}\) \*/\1  /'
}

check_build_file() {  # $1 stage/<sha>: finni.apk.build = one line, 7 hex = short manifest commit
  local f="$1/eksperty/files/$BUILD_FILE" got mc
  [ -f "$f" ] || die "no $f"
  got=$(cat "$f")
  { [ "$(wc -l < "$f")" = 1 ] && [ "$(wc -c < "$f")" = 8 ] && [[ "$got" =~ ^[0-9a-f]{7}$ ]]; } \
    || die "$f must be one line of 7 hex chars (short build commit), got '$got'"
  mc=$(awk -F'\t' '$1=="finni.apk" {print $5}' "$1/manifest.tsv")
  [ "$got" = "${mc:0:7}" ] || die "$f says $got, manifest.tsv commit is ${mc:-none}"
}

gate_val() {  # $1 report, $2 key -> value; the key must appear exactly once as "key=value"
  local n; n=$(grep -c "^$2=" "$1" || true)
  [ "$n" = 1 ] || die "$1: key '$2' must appear exactly once (found $n)"
  sed -n "s/^$2=//p" "$1"
}

check_gate() {  # $1 release-gate.txt, $2 full commit being staged
  local g="$1" sha="$2" kind c passed log lf
  [ -f "$g" ] || die "no release gate report: $g"
  # byte count, not grep: Git Bash grep strips CR before matching
  [ "$(tr -d '\r' < "$g" | wc -c)" = "$(wc -c < "$g")" ] \
    || die "$g has CR line endings (write it with tools/release_gate.sh, do not edit it)"
  kind=$(gate_val "$g" gate)
  c=$(gate_val "$g" commit)
  [ "$c" = "$sha" ] || die "release gate is for commit '$c', not $sha"
  case "$kind" in
    ci) [ "$(gate_val "$g" ci_conclusion)" = success ] || die "$g: ci_conclusion is not success" ;;
    local)
      [ "$(gate_val "$g" tree)" = clean ] || die "$g: tree was not clean during the gate run"
      [ "$(gate_val "$g" analyze_exit)" = 0 ] || die "$g: flutter analyze exit is not 0"
      [ "$(gate_val "$g" test_exit)" = 0 ] || die "$g: flutter test exit is not 0"
      [ "$(gate_val "$g" tests_failed)" = 0 ] || die "$g: tests_failed is not 0"
      passed=$(gate_val "$g" tests_passed)
      [[ "$passed" =~ ^[1-9][0-9]*$ ]] || die "$g: tests_passed is '$passed' (no tests ran)"
      log=$(gate_val "$g" log)
      [[ "$log" =~ ^[A-Za-z0-9._-]+$ ]] || die "$g: log must be a file name next to the report, got '$log'"
      lf="$(dirname "$g")/$log"
      [ -f "$lf" ] || die "no gate log $lf"
      [ "$(sha256sum "$lf" | cut -d' ' -f1)" = "$(gate_val "$g" log_sha256)" ] \
        || die "$lf does not match log_sha256 (log changed after the run)"
      grep -qxF "== commit $sha" "$lf" || die "$lf is not the log of $sha"
      grep -q 'No issues found!' "$lf" || die "$lf: flutter analyze did not say 'No issues found!'"
      grep -qE "^[0-9:]+ \+$passed( ~[0-9]+)?: All tests passed!\$" "$lf" \
        || die "$lf: no '+$passed: All tests passed!' line"
      [ "$(gate_val "$g" analyze_cmd)" = "flutter analyze" ] || die "$g: analyze_cmd is not 'flutter analyze'"
      # last on purpose: a partial run passes everything above and must still stop here
      [ "$(gate_val "$g" test_cmd)" = "flutter test" ] \
        || die "$g: test_cmd is '$(gate_val "$g" test_cmd)', not the full 'flutter test' (partial run)"
      ;;
    *) die "$g: unknown gate '$kind' (expected local or ci)" ;;
  esac
}

check_manifest() {  # $1 apk: package, minSdk, debuggable, permissions, versionCode (app/finlit/tool)
  local out
  [ -f "$TOOL_DIR/check_manifest.sh" ] || die "no $TOOL_DIR/check_manifest.sh (set FINNI_TOOL_DIR)"
  out=$(bash "$TOOL_DIR/check_manifest.sh" "$1" 2>&1) || die "$(printf '%s\n' "$out" | tail -1)"
}

check_stage() {  # $1 stage/<sha>
  local d="${1%/}" sha f name want got bytes rows
  sha=$(basename "$d")
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "stage dir name '$sha' is not a full commit sha"
  [ -f "$d/manifest.tsv" ] || die "no $d/manifest.tsv"
  check_gate "$d/$GATE_NAME" "$sha"
  check_web "$d/demo"
  [ -f "$d/demo.sha256sums" ] || die "no $d/demo.sha256sums"
  ( cd "$d/demo" && sha256sum -c --quiet --strict ../demo.sha256sums >/dev/null 2>&1 ) \
    || die "demo/ does not match demo.sha256sums (a web file changed or is missing)"
  [ "$(hash_tree "$d/demo" | wc -l)" = "$(wc -l < "$d/demo.sha256sums")" ] \
    || die "demo/ has files not listed in demo.sha256sums"
  [ "$(LC_ALL=C ls -A "$d/eksperty/files" 2>/dev/null | LC_ALL=C sort | tr '\n' ' ')" = "$FILES_EXACT" ] \
    || die "eksperty/files must hold exactly: $FILES_EXACT"
  rows=0
  for name in $APKS; do
    f="$d/eksperty/files/$name"
    [ -f "$f" ] || die "missing APK: $f"
    [ -f "$f.sha256" ] || die "no $f.sha256"
    want=$(cut -d' ' -f1 "$f.sha256")
    [ "$(cut -d' ' -f3- "$f.sha256")" = "$name" ] || die "$f.sha256 names another file"
    got=$(sha256sum "$f" | cut -d' ' -f1)
    [ "$want" = "$got" ] || die "sha256 mismatch: $f"
    bytes=$(stat -c %s "$f")
    awk -F'\t' -v n="$name" -v b="$bytes" -v h="$got" -v c="$sha" -v s="$SIGNER_DN" \
      '$1==n && $2==b && $3==h && $4==s && $5==c {ok=1} END {exit !ok}' "$d/manifest.tsv" \
      || die "manifest.tsv row does not match $name ($bytes bytes, $got, commit $sha)"
    check_apk_signer "$f" >/dev/null
    check_manifest "$f"
    rows=$((rows + 1))
  done
  awk -F'\t' -v h="$(sha256sum "$d/demo.sha256sums" | cut -d' ' -f1)" -v c="$sha" \
    '$1=="demo/" && $3==h && $5==c {ok=1} END {exit !ok}' "$d/manifest.tsv" \
    || die "manifest.tsv demo/ row does not match demo.sha256sums"
  [ "$(($(wc -l < "$d/manifest.tsv") - 1))" = "$((rows + 1))" ] || die "manifest.tsv has extra rows"
  check_build_file "$d"
  echo "STAGE OK: $d"
}

if [ "${1:-}" = "--check" ]; then
  [ -n "${2:-}" ] || die "usage: --check stage/<sha>"
  check_stage "$2"
  exit 0
fi

REF="${1:-trial/rc-7d}"
[ -d "$APP" ] || die "run from the repo root ($APP not found)"

# Key first: without it the build would "succeed" with a debug signature.
KEYP="$APP/android/key.properties"
if [ ! -f "$KEYP" ]; then
  [ -n "${FINNI_KEY_PROPERTIES:-}" ] && [ -f "$FINNI_KEY_PROPERTIES" ] \
    || die "no release key: $KEYP missing and FINNI_KEY_PROPERTIES not set"
  trap 'rm -f "$KEYP"' EXIT
  trap 'exit 130' INT TERM
  trap 'exit 129' HUP
  cp "$FINNI_KEY_PROPERTIES" "$KEYP"
fi

git fetch -q origin 2>/dev/null || true
SHA=$(git rev-parse --verify -q "origin/$REF^{commit}" 2>/dev/null || git rev-parse --verify -q "$REF^{commit}") \
  || die "unknown ref $REF"
[ "$(git rev-parse HEAD)" = "$SHA" ] || die "HEAD is not $REF ($SHA); checkout it first"
[ -z "$(git status --porcelain)" ] || die "working tree is not clean"
LOCAL_GATE=0
if [ "${FINNI_RELEASE_GATE+set}" = set ]; then
  # Local gate (Denis 18.10: CI does not run because of GitHub billing). Set -> must pass, no fallback.
  [ -n "$FINNI_RELEASE_GATE" ] || die "FINNI_RELEASE_GATE is set but empty"
  check_gate "$FINNI_RELEASE_GATE" "$SHA"
  [ "$(gate_val "$FINNI_RELEASE_GATE" gate)" = local ] \
    || die "FINNI_RELEASE_GATE must be a local gate report (gate=local from tools/release_gate.sh)"
  LOCAL_GATE=1
  # keep copies: the report may live inside the stage dir that is about to be replaced
  GATE_TMP=$(mktemp -d)
  cp "$FINNI_RELEASE_GATE" "$GATE_TMP/$GATE_NAME"
  cp "$(dirname "$FINNI_RELEASE_GATE")/$(gate_val "$FINNI_RELEASE_GATE" log)" "$GATE_TMP/"
  echo "GATE OK: local, $(gate_val "$FINNI_RELEASE_GATE" tests_passed) tests, $(sed -n 's/^note=//p' "$FINNI_RELEASE_GATE")"
  CI_RUN=""
else
  CI=$(gh run list --commit "$SHA" --workflow ci.yml --json conclusion,databaseId \
    -q '.[0] | select(.) | "\(.conclusion) \(.databaseId)"' 2>/dev/null || true)
  CONC="${CI%% *}"
  [ "$CONC" = "success" ] \
    || die "CI on $SHA is '${CONC:-none}', not success (no CI: set FINNI_RELEASE_GATE to the report of tools/release_gate.sh)"
  CI_RUN="${CI#* }"
  echo "GATE OK: CI run $CI_RUN"
fi
command -v flutter >/dev/null 2>&1 || die "flutter not on PATH"

OUT="${FINNI_STAGE_ROOT:-stage}/$SHA"
rm -rf "$OUT"
mkdir -p "$OUT/demo" "$OUT/eksperty/files"
if [ $LOCAL_GATE -eq 1 ]; then
  cp "$GATE_TMP"/* "$OUT/" && rm -rf "$GATE_TMP"
else
  printf 'gate=ci\ncommit=%s\nci_conclusion=success\nci_run=%s\n' "$SHA" "$CI_RUN" > "$OUT/$GATE_NAME"
fi

# The "Сборка ..." line in the app shows BUILD_SHA (default "dev"); same 7 hex as finni.apk.build.
DEFINE="--dart-define=BUILD_SHA=${SHA:0:7}"
# MSYS_NO_PATHCONV: Git Bash would turn "/demo/" into "C:/Program Files/Git/demo/" for flutter.bat
( cd "$APP" && MSYS_NO_PATHCONV=1 flutter build web --release --base-href /demo/ --no-wasm-dry-run "$DEFINE" ) \
  || die "web build failed"
cp -r "$APP/build/web/." "$OUT/demo/"
check_web "$OUT/demo"
hash_tree "$OUT/demo" > "$OUT/demo.sha256sums"

( cd "$APP" && flutter build apk --release --android-project-arg kotlin.incremental=false "$DEFINE" ) \
  || die "universal APK build failed"
cp "$APP/build/app/outputs/flutter-apk/app-release.apk" "$OUT/eksperty/files/finni.apk"
( cd "$APP" && flutter build apk --release --split-per-abi --target-platform android-arm64 \
    --android-project-arg kotlin.incremental=false "$DEFINE" ) || die "arm64 APK build failed"
cp "$APP/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk" "$OUT/eksperty/files/finni-arm64-v8a.apk"
bash "$TOOL_DIR/check_size.sh" "$OUT"/eksperty/files/*.apk || die "size check failed"

printf 'name\tbytes\tsha256\tsigner\tcommit\n' > "$OUT/manifest.tsv"
for name in $APKS; do
  f="$OUT/eksperty/files/$name"
  dn=$(check_apk_signer "$f")
  h=$(sha256sum "$f" | cut -d' ' -f1)
  echo "$h  $name" > "$f.sha256"
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$(stat -c %s "$f")" "$h" "$dn" "$SHA" >> "$OUT/manifest.tsv"
done
printf '%s\t%s\t%s\t%s\t%s\n' "demo/" "$(du -sb "$OUT/demo" | cut -f1)" \
  "$(sha256sum "$OUT/demo.sha256sums" | cut -d' ' -f1)" "-" "$SHA" >> "$OUT/manifest.tsv"
# SHA = origin/REF, already checked to equal HEAD: the commit the APKs were built from.
printf '%s\n' "${SHA:0:7}" > "$OUT/eksperty/files/$BUILD_FILE"

check_stage "$OUT"
cat "$OUT/manifest.tsv"
