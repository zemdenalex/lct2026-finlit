#!/usr/bin/env bash
# Local half of the 19.10 release: build and stage everything that goes to the three links,
# without uploading anything. Server part (/demo/, /eksperty/files/, public repo) is separate.
#
#   tools/stage_release.sh [REF]            # build + stage (REF: branch or commit, default trial/rc-7d)
#   tools/stage_release.sh --check DIR      # re-check an already staged stage/<sha>/ folder
#
# Build mode (run from the repo root, in a worktree whose HEAD is REF):
#   1. HEAD == REF, tree clean, CI on that commit green (gh run list).
#   2. Release key: app/finlit/android/key.properties, or $FINNI_KEY_PROPERTIES copied in for the build
#      and removed afterwards (trap). No key -> stop: without it Gradle silently signs with the debug key.
#   3. Web: flutter build web --release --base-href /demo/ ; index.html must carry <base href="/demo/">.
#   4. APK: universal + arm64 (split-per-abi), JAVA_HOME = Android Studio jbr, kotlin.incremental=false
#      (project on E:, pub cache on C: - incremental Kotlin cache breaks across drives).
#   5. Signature: apksigner --print-certs must show CN=LCT 2026 Team (a debug build fails here).
#   6. stage/<sha>/demo/ , stage/<sha>/eksperty/files/{finni.apk,finni-arm64-v8a.apk,*.sha256},
#      stage/<sha>/manifest.tsv (name, bytes, sha256, signer, commit). Then runs --check on it.
# Secrets are never printed: only the certificate DN and its SHA-256 (public).
set -euo pipefail

SIGNER='CN=LCT 2026 Team'
APP=app/finlit
JBR_DEFAULT='C:/Program Files/Android/Android Studio/jbr'
SDK_DEFAULT="${LOCALAPPDATA:-C:/Users/$USERNAME/AppData/Local}/Android/Sdk"

die() { echo "STAGE FAILED: $*" >&2; exit 1; }

apksigner() {
  local bt
  bt=$(ls -d "${ANDROID_SDK_ROOT:-$SDK_DEFAULT}"/build-tools/*/ 2>/dev/null | sort -V | tail -1)
  [ -n "$bt" ] || die "apksigner not found (Android SDK build-tools)"
  if [ -x "$bt/apksigner.bat" ]; then "$bt/apksigner.bat" "$@"; else "$bt/apksigner" "$@"; fi
}

check_apk_signer() {  # $1 apk -> prints DN; fails unless it is the team key
  local out
  out=$(apksigner verify --print-certs "$1" 2>&1) || die "apksigner verify failed: $1"
  echo "$out" | grep -q "certificate DN: $SIGNER" || die "$1 is not signed by '$SIGNER' (debug key?)"
  echo "$out" | grep -m1 "certificate DN" | sed 's/.*certificate DN: //'
}

check_web() {  # $1 demo dir
  [ -f "$1/index.html" ] || die "no $1/index.html"
  grep -q '<base href="/demo/">' "$1/index.html" || die "$1/index.html: base href is not /demo/ (assets would 404 under /demo/)"
}

check_stage() {  # $1 stage/<sha>
  local d="$1" f want got
  [ -f "$d/manifest.tsv" ] || die "no $d/manifest.tsv"
  check_web "$d/demo"
  for f in "$d"/eksperty/files/*.apk; do
    [ -f "$f.sha256" ] || die "no $f.sha256"
    want=$(cut -d' ' -f1 "$f.sha256")
    got=$(sha256sum "$f" | cut -d' ' -f1)
    [ "$want" = "$got" ] || die "sha256 mismatch: $f"
    grep -q "$(basename "$f")	$(stat -c %s "$f")	$got	" "$d/manifest.tsv" || die "manifest does not match $f"
    check_apk_signer "$f" >/dev/null
  done
  echo "STAGE OK: $d"
}

if [ "${1:-}" = "--check" ]; then
  [ -n "${2:-}" ] || die "usage: --check stage/<sha>"
  check_stage "$2"
  exit 0
fi

REF="${1:-trial/rc-7d}"
[ -d "$APP" ] || die "run from the repo root ($APP not found)"

# Ключ — первым: без него сборка «удалась» бы с debug-подписью.
KEYP="$APP/android/key.properties"
if [ ! -f "$KEYP" ]; then
  [ -n "${FINNI_KEY_PROPERTIES:-}" ] && [ -f "$FINNI_KEY_PROPERTIES" ] \
    || die "no release key: $KEYP missing and FINNI_KEY_PROPERTIES not set"
  cp "$FINNI_KEY_PROPERTIES" "$KEYP"
  trap 'rm -f "$KEYP"' EXIT
fi

git fetch -q origin 2>/dev/null || true
SHA=$(git rev-parse --verify -q "origin/$REF^{commit}" 2>/dev/null || git rev-parse --verify "$REF^{commit}") \
  || die "unknown ref $REF"
[ "$(git rev-parse HEAD)" = "$SHA" ] || die "HEAD is not $REF ($SHA); checkout it first"
[ -z "$(git status --porcelain)" ] || die "working tree is not clean"
CI=$(gh run list --commit "$SHA" --workflow ci.yml --json conclusion -q '.[0].conclusion' 2>/dev/null || true)
[ "$CI" = "success" ] || die "CI on $SHA is '${CI:-none}', not success"

export JAVA_HOME="${JAVA_HOME:-$JBR_DEFAULT}"
export PATH="$JAVA_HOME/bin:$PATH"
OUT="stage/$SHA"
rm -rf "$OUT"
mkdir -p "$OUT/demo" "$OUT/eksperty/files"

( cd "$APP" && flutter build web --release --base-href /demo/ ) || die "web build failed"
cp -r "$APP/build/web/." "$OUT/demo/"
check_web "$OUT/demo"

( cd "$APP" && flutter build apk --release --android-project-arg kotlin.incremental=false ) || die "universal APK build failed"
cp "$APP/build/app/outputs/flutter-apk/app-release.apk" "$OUT/eksperty/files/finni.apk"
( cd "$APP" && flutter build apk --release --split-per-abi --target-platform android-arm64 \
    --android-project-arg kotlin.incremental=false ) || die "arm64 APK build failed"
cp "$APP/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk" "$OUT/eksperty/files/finni-arm64-v8a.apk"

printf 'name\tbytes\tsha256\tsigner\tcommit\n' > "$OUT/manifest.tsv"
for f in "$OUT"/eksperty/files/*.apk; do
  dn=$(check_apk_signer "$f")
  h=$(sha256sum "$f" | cut -d' ' -f1)
  echo "$h  $(basename "$f")" > "$f.sha256"
  printf '%s\t%s\t%s\t%s\t%s\n' "$(basename "$f")" "$(stat -c %s "$f")" "$h" "$dn" "$SHA" >> "$OUT/manifest.tsv"
done

check_stage "$OUT"
cat "$OUT/manifest.tsv"
