#!/usr/bin/env bash
# Traps for tools/stage_release.sh (incl. the local release gate) and app/finlit/tool/check_manifest.sh,
# without heavy builds (~3 min: 44 cases; --mutants ~4 min: 15 mutants).
#
#   tools/test_stage_release.sh              # every case; exit code = number of failed cases
#   tools/test_stage_release.sh --mutants    # break each check in a copy of the script and show the suite goes red
#
# Needs one APK signed with the team key, versionCode >= 3 (no secrets: only the signed output):
#   FINNI_TEST_APK=<path>   or the newest stage/*/eksperty/files/finni-arm64-v8a.apk in the repo root.
# Debug-signed and "same DN, other key" APKs are made from it with throwaway keystores (test-only passwords);
# manifest_debug_key re-signs it with this machine's ~/.android/debug.keystore (public password "android").
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="${STAGE_SCRIPT:-$ROOT/tools/stage_release.sh}"
# mutants run a copy of the script from a temp dir: point it at the real app/finlit/tool
export FINNI_TOOL_DIR="${FINNI_TOOL_DIR:-$ROOT/app/finlit/tool}"
export JAVA_HOME="${JAVA_HOME:-C:/Program Files/Android/Android Studio/jbr}"
export PATH="$(cygpath -u "$JAVA_HOME" 2>/dev/null || echo "$JAVA_HOME")/bin:$PATH"
SDK="${ANDROID_SDK_ROOT:-${LOCALAPPDATA:-C:/Users/${USERNAME:-zd}/AppData/Local}/Android/Sdk}"
SIGNER_DN='CN=LCT 2026 Team, OU=H004, O=lct2026-finlit, L=Moscow, C=RU'
SHA=0123456789abcdef0123456789abcdef01234567   # fake commit = stage dir name

winpath() { cygpath -m "$1" 2>/dev/null || echo "$1"; }
apksigner() {
  local bt; bt=$(ls -d "$SDK"/build-tools/*/ 2>/dev/null | sort -V | tail -1)
  if [ -f "$bt/apksigner.bat" ]; then "$bt/apksigner.bat" "$@"; else "$bt/apksigner" "$@"; fi
}

# ---------- fixtures (built once per run, or reused via FX_DIR) ----------
prepare_fixtures() {
  local team="${FINNI_TEST_APK:-}"
  if [ -z "$team" ]; then team=$(ls -t "$ROOT"/stage/*/eksperty/files/finni-arm64-v8a.apk 2>/dev/null | head -1); fi
  [ -n "$team" ] && [ -f "$team" ] || { echo "no team-signed APK: set FINNI_TEST_APK" >&2; exit 2; }
  FX="${FX_DIR:-$(winpath "$(mktemp -d)")}"
  if [ -f "$FX/imposter.apk" ]; then return; fi
  cp "$team" "$FX/team.apk"
  apksigner verify --print-certs "$FX/team.apk" 2>&1 | grep -qF "certificate DN: $SIGNER_DN" \
    || { echo "FINNI_TEST_APK is not signed by the team key" >&2; exit 2; }
  keytool -genkeypair -keystore "$FX/debug.jks" -storepass test123 -keypass test123 -alias d -keyalg RSA \
    -keysize 2048 -validity 1 -dname 'CN=Android Debug, O=Android, C=US' >/dev/null 2>&1
  keytool -genkeypair -keystore "$FX/imposter.jks" -storepass test123 -keypass test123 -alias i -keyalg RSA \
    -keysize 2048 -validity 1 -dname "$SIGNER_DN" >/dev/null 2>&1
  apksigner sign --ks "$FX/debug.jks" --ks-pass pass:test123 --out "$FX/debug.apk" "$FX/team.apk" >/dev/null 2>&1
  apksigner sign --ks "$FX/imposter.jks" --ks-pass pass:test123 --out "$FX/imposter.apk" "$FX/team.apk" >/dev/null 2>&1
  [ -f "$FX/debug.apk" ] && [ -f "$FX/imposter.apk" ] || { echo "could not build signed fixtures" >&2; exit 2; }
}

hash_tree() { ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ) | sed 's/^\([0-9a-f]\{64\}\) \*/\1  /'; }

# A valid stage dir: $1 = parent dir; APK fixture for each name via $2 / $3 (default team)
make_stage() {
  local d="$1/$SHA" a1="${2:-$FX/team.apk}" a2="${3:-$FX/team.apk}" n f h
  mkdir -p "$d/demo/assets" "$d/eksperty/files"
  printf '<!DOCTYPE html><html><head><base href="/demo/"></head><body></body></html>\n' > "$d/demo/index.html"
  echo 'void 0;' > "$d/demo/main.dart.js"
  echo '{}' > "$d/demo/assets/AssetManifest.json"
  hash_tree "$d/demo" > "$d/demo.sha256sums"
  cp -l "$a1" "$d/eksperty/files/finni.apk" 2>/dev/null || cp "$a1" "$d/eksperty/files/finni.apk"
  cp -l "$a2" "$d/eksperty/files/finni-arm64-v8a.apk" 2>/dev/null || cp "$a2" "$d/eksperty/files/finni-arm64-v8a.apk"
  printf 'gate=ci\ncommit=%s\nci_conclusion=success\nci_run=1\n' "$SHA" > "$d/release-gate.txt"
  restamp "$d"
  echo "$d"
}

# A local gate report + log as tools/release_gate.sh writes them: $1 dir, $2 commit, then key=value overrides
make_gate() {
  local d="$1" c="$2" kv; shift 2
  mkdir -p "$d"
  printf '== commit %s\n== flutter analyze\nNo issues found! (ran in 1.0s)\n== analyze exit 0\n== flutter test --reporter expanded\n00:42 +1986: All tests passed!\n== test exit 0\n' \
    "$c" > "$d/release-gate.log"
  { echo gate=local; echo "commit=$c"; echo tree=clean; echo 'flutter=Flutter 3.41.7'
    echo 'analyze_cmd=flutter analyze'; echo analyze_exit=0; echo 'test_cmd=flutter test'; echo test_exit=0
    echo tests_passed=1986; echo tests_failed=0; echo log=release-gate.log
    echo "log_sha256=$(sha256sum "$d/release-gate.log" | cut -d' ' -f1)"
    echo 'note=CI не запускался из-за биллинга GitHub, гейт локальный'; } > "$d/release-gate.txt"
  for kv in "$@"; do sed -i "s|^${kv%%=*}=.*|$kv|" "$d/release-gate.txt"; done
  echo "$d/release-gate.txt"
}

restamp() {  # rewrite .sha256 + manifest for whatever files are in $1 (as the build would)
  local d="$1" n f h
  printf 'name\tbytes\tsha256\tsigner\tcommit\n' > "$d/manifest.tsv"
  for n in finni.apk finni-arm64-v8a.apk; do
    f="$d/eksperty/files/$n"; [ -f "$f" ] || continue
    h=$(sha256sum "$f" | cut -d' ' -f1)
    echo "$h  $n" > "$f.sha256"
    printf '%s\t%s\t%s\t%s\t%s\n' "$n" "$(stat -c %s "$f")" "$h" "$SIGNER_DN" "$SHA" >> "$d/manifest.tsv"
  done
  printf 'demo/\t0\t%s\t-\t%s\n' "$(sha256sum "$d/demo.sha256sums" | cut -d' ' -f1)" "$SHA" >> "$d/manifest.tsv"
  printf '%s\n' "${SHA:0:7}" > "$d/eksperty/files/finni.apk.build"
}

# ---------- runner ----------
FAILED=0; FAILED_NAMES=""
want() {  # want <case> <expected substring | OK> <cmd...>
  local name="$1" exp="$2"; shift 2
  local out rc
  out=$("$@" 2>&1); rc=$?
  if [ "$exp" = OK ]; then
    if [ $rc -eq 0 ] && grep -q '^STAGE OK' <<<"$out"; then echo "PASS  $name"; return; fi
  elif [ $rc -ne 0 ] && grep -qF "STAGE FAILED: " <<<"$out" && grep -qF "$exp" <<<"$out"; then
    local l; l=$(grep -m1 "STAGE FAILED" <<<"$out"); [ ${#l} -gt 90 ] && l="...${l: -90}"
    echo "PASS  $name  ($l)"; return
  fi
  echo "FAIL  $name  (rc=$rc, expected '$exp', got: $(tail -1 <<<"$out" | cut -c1-140))"
  FAILED=$((FAILED + 1)); FAILED_NAMES="$FAILED_NAMES $name"
}
selected() { [ -z "${ONLY:-}" ] || [[ " $ONLY " == *" $1 "* ]]; }
chk() { bash "$SCRIPT" --check "$1"; }

run_check_cases() {
  local W d; W=$(winpath "$(mktemp -d)")
  if selected ok; then d=$(make_stage "$W/ok"); want ok OK chk "$d"; fi
  if selected debug_apk; then
    d=$(make_stage "$W/debug" "$FX/team.apk" "$FX/debug.apk"); want debug_apk "is not signed by" chk "$d"; fi
  if selected imposter_key; then
    d=$(make_stage "$W/imp" "$FX/imposter.apk"); want imposter_key "is not the team key" chk "$d"; fi
  if selected base_href_root; then
    d=$(make_stage "$W/base"); sed -i 's|<base href="/demo/">|<base href="/">|' "$d/demo/index.html"
    hash_tree "$d/demo" > "$d/demo.sha256sums"; restamp "$d"
    want base_href_root "base href is not /demo/" chk "$d"; fi
  if selected sha_file_wrong; then
    d=$(make_stage "$W/shaf"); echo "$(printf 'f%.0s' $(seq 64))  finni.apk" > "$d/eksperty/files/finni.apk.sha256"
    want sha_file_wrong "sha256 mismatch" chk "$d"; fi
  if selected apk_byte_flipped; then
    d=$(make_stage "$W/flip"); rm "$d/eksperty/files/finni.apk"; cp "$FX/team.apk" "$d/eksperty/files/finni.apk"
    printf '\xde\xad' | dd of="$d/eksperty/files/finni.apk" bs=1 seek=1000000 conv=notrunc 2>/dev/null
    want apk_byte_flipped "sha256 mismatch" chk "$d"; fi
  if selected apk_missing; then
    d=$(make_stage "$W/miss"); rm "$d/eksperty/files/finni-arm64-v8a.apk"*; restamp "$d"
    want apk_missing "must hold exactly" chk "$d"; fi
  if selected demo_file_changed; then
    d=$(make_stage "$W/demo"); echo 'tampered;' > "$d/demo/main.dart.js"
    want demo_file_changed "does not match demo.sha256sums" chk "$d"; fi
  if selected manifest_wrong; then
    d=$(make_stage "$W/man"); sed -i 's/^\(finni\.apk\t\)[0-9]*/\11/' "$d/manifest.tsv"
    want manifest_wrong "manifest.tsv row does not match" chk "$d"; fi
  # finni.apk.build: one line, 7 hex, = first 7 chars of the manifest commit
  local B=eksperty/files/finni.apk.build
  if selected build_missing; then
    d=$(make_stage "$W/bmiss"); rm "$d/$B"; want build_missing "finni.apk.build" chk "$d"; fi
  if selected build_empty; then
    d=$(make_stage "$W/bempty"); : > "$d/$B"; want build_empty "must be one line" chk "$d"; fi
  if selected build_not_hex; then
    d=$(make_stage "$W/bhex"); printf 'g123456\n' > "$d/$B"; want build_not_hex "must be one line" chk "$d"; fi
  if selected build_full_sha; then
    d=$(make_stage "$W/bfull"); printf '%s\n' "$SHA" > "$d/$B"; want build_full_sha "must be one line" chk "$d"; fi
  if selected build_two_lines; then
    d=$(make_stage "$W/b2"); printf '%s\n%s\n' "${SHA:0:7}" "${SHA:0:7}" > "$d/$B"
    want build_two_lines "must be one line" chk "$d"; fi
  if selected build_no_newline; then
    d=$(make_stage "$W/bnonl"); printf '%s' "${SHA:0:7}" > "$d/$B"; want build_no_newline "must be one line" chk "$d"; fi
  if selected build_crlf; then
    d=$(make_stage "$W/bcrlf"); printf '%s\r\n' "${SHA:0:7}" > "$d/$B"; want build_crlf "must be one line" chk "$d"; fi
  if selected build_mismatch; then
    # cf9dc0e = what the server holds since 29.09: a stale .build left next to a new APK
    d=$(make_stage "$W/bmis"); printf 'cf9dc0e\n' > "$d/$B"; want build_mismatch "manifest.tsv commit is" chk "$d"; fi
  # release-gate.txt next to the artifacts: the gate this build passed, for this very commit
  if selected stage_gate_local; then
    d=$(make_stage "$W/glocal"); make_gate "$d" "$SHA" >/dev/null; want stage_gate_local OK chk "$d"; fi
  if selected stage_gate_missing; then
    d=$(make_stage "$W/gmiss"); rm "$d/release-gate.txt"; want stage_gate_missing "no release gate report" chk "$d"; fi
  if selected stage_gate_other_sha; then
    d=$(make_stage "$W/gsha"); make_gate "$d" "fedcba9876543210fedcba9876543210fedcba98" >/dev/null
    want stage_gate_other_sha "release gate is for commit" chk "$d"; fi
  if selected stage_gate_log_tampered; then
    d=$(make_stage "$W/glog"); make_gate "$d" "$SHA" >/dev/null; echo 'extra' >> "$d/release-gate.log"
    want stage_gate_log_tampered "does not match log_sha256" chk "$d"; fi
  # stage --check runs app/finlit/tool/check_manifest.sh on each APK (versionCode >= 2 by default)
  if selected old_version_code; then
    d=$(make_stage "$W/vc"); want old_version_code "' < 3000 (must be above the 29.09 build" env FINNI_MIN_VERSION_CODE=3000 bash "$SCRIPT" --check "$d"; fi
  rm -rf "$W"
}

# app/finlit/tool/check_manifest.sh on its own (APK; the AAB path is checked by hand on a real AAB)
run_manifest_cases() {
  local CM="$FINNI_TOOL_DIR/check_manifest.sh"
  mok() { local o; o=$(bash "$CM" "$@" 2>&1) && grep -q '^MANIFEST OK' <<<"$o" && echo 'STAGE OK' || { echo "STAGE FAILED: $o"; return 1; }; }
  if selected manifest_ok; then want manifest_ok OK mok "$FX/team.apk"; fi
  if selected manifest_vc_low; then
    want manifest_vc_low "must be above the 29.09 build" env FINNI_MIN_VERSION_CODE=3000 bash -c "$(declare -f mok); CM='$CM'; mok '$FX/team.apk'"; fi
  if selected manifest_other_key; then want manifest_other_key "is not the team key" mok "$FX/debug.apk"; fi
  if selected manifest_debug_key && [ -f "$HOME/.android/debug.keystore" ]; then
    # signed with this machine's real debug key and that key pinned: the debug-key guard must still refuse
    [ -f "$FX/realdebug.apk" ] || apksigner sign --ks "$HOME/.android/debug.keystore" --ks-pass pass:android \
      --ks-key-alias androiddebugkey --out "$FX/realdebug.apk" "$FX/team.apk" >/dev/null 2>&1
    local dfp; dfp=$(apksigner verify --print-certs "$FX/realdebug.apk" 2>&1 | tr -d '\r' | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)
    want manifest_debug_key "signed with the debug key" env FINNI_CERT_SHA256="$dfp" bash -c "$(declare -f mok); CM='$CM'; mok '$FX/realdebug.apk'"
  fi
}

# Build mode: only the gates before the build (no flutter is started on any of these paths).
run_build_cases() {
  local W R A; W=$(winpath "$(mktemp -d)")
  if selected no_key; then
    mkdir -p "$W/nokey/app/finlit/android"
    want no_key "no release key" bash -c "cd '$W/nokey' && env -u FINNI_KEY_PROPERTIES bash '$SCRIPT' trial/rc-7d"
    want no_key_bad_path "no release key" \
      bash -c "cd '$W/nokey' && FINNI_KEY_PROPERTIES='$W/nope.properties' bash '$SCRIPT' trial/rc-7d"
  fi
  R="$W/repo"; mkdir -p "$R/app/finlit/android"
  ( cd "$R" && git init -q && git config core.autocrlf false &&echo 'app/finlit/android/key.properties' > .gitignore && echo a > f \
    && git add . && git -c user.name=t -c user.email=t@t commit -qm a && echo b > f \
    && git -c user.name=t -c user.email=t@t commit -qam b )
  A=$(git -C "$R" rev-parse HEAD~1)
  echo 'storePassword=FAKE-TEST-ONLY' > "$W/fake.properties"
  if selected head_not_ref; then
    want head_not_ref "HEAD is not" bash -c "cd '$R' && FINNI_KEY_PROPERTIES='$W/fake.properties' bash '$SCRIPT' $A"
  fi
  if selected key_removed_after_fail; then
    # the copied key must not outlive a failed run (trap EXIT)
    bash -c "cd '$R' && FINNI_KEY_PROPERTIES='$W/fake.properties' bash '$SCRIPT' $A" >/dev/null 2>&1
    if [ -f "$R/app/finlit/android/key.properties" ]; then
      echo "FAIL  key_removed_after_fail  (key.properties left in the tree)"; FAILED=$((FAILED + 1))
      FAILED_NAMES="$FAILED_NAMES key_removed_after_fail"
    else echo "PASS  key_removed_after_fail"; fi
  fi
  if selected dirty_tree; then
    echo x > "$R/untracked.txt"
    want dirty_tree "working tree is not clean" bash -c "cd '$R' && FINNI_KEY_PROPERTIES='$W/fake.properties' bash '$SCRIPT' HEAD"
    rm "$R/untracked.txt"
  fi
  if selected ci_not_green; then
    want ci_not_green "not success" bash -c "cd '$R' && env -u FINNI_RELEASE_GATE FINNI_KEY_PROPERTIES='$W/fake.properties' bash '$SCRIPT' HEAD"
  fi
  # Local gate instead of CI. A stub `flutter` that only fails stands in for the build: reaching
  # "web build failed" means every gate before the build passed (no real flutter is started).
  local H G; H=$(git -C "$R" rev-parse HEAD)
  mkdir -p "$W/bin"; printf '#!/usr/bin/env bash\necho "STUB flutter $*"; exit 1\n' > "$W/bin/flutter"; chmod +x "$W/bin/flutter"
  gate_run() {  # $1 report path
    bash -c "cd '$R' && PATH='$W/bin':\"\$PATH\" FINNI_KEY_PROPERTIES='$W/fake.properties' FINNI_RELEASE_GATE='$1' \
      FINNI_STAGE_ROOT='$W/stage' bash '$SCRIPT' HEAD"
  }
  if selected gate_ok; then
    G=$(make_gate "$W/g_ok" "$H"); want gate_ok "web build failed" gate_run "$G"; fi
  if selected gate_other_sha; then
    G=$(make_gate "$W/g_sha" "$A"); want gate_other_sha "release gate is for commit '$A'" gate_run "$G"; fi
  if selected gate_short_sha; then
    G=$(make_gate "$W/g_short" "${H:0:7}"); want gate_short_sha "release gate is for commit" gate_run "$G"; fi
  if selected gate_analyze_exit1; then
    G=$(make_gate "$W/g_an" "$H" analyze_exit=1); want gate_analyze_exit1 "analyze exit is not 0" gate_run "$G"; fi
  if selected gate_test_exit1; then
    G=$(make_gate "$W/g_te" "$H" test_exit=1); want gate_test_exit1 "test exit is not 0" gate_run "$G"; fi
  if selected gate_missing_file; then
    want gate_missing_file "no release gate report" gate_run "$W/nope/release-gate.txt"; fi
  if selected gate_partial_run; then
    G=$(make_gate "$W/g_part" "$H" "test_cmd=flutter test test/features/settings_test.dart")
    want gate_partial_run "partial run" gate_run "$G"; fi
  if selected gate_log_tampered; then
    G=$(make_gate "$W/g_log" "$H"); sed -i 's/+1986: All/+1985: All/' "$W/g_log/release-gate.log"
    want gate_log_tampered "does not match log_sha256" gate_run "$G"; fi
  if selected gate_no_ci_fallback; then
    # a set-but-broken local gate must not quietly fall back to CI or pass
    G=$(make_gate "$W/g_fb" "$H" tests_passed=0); want gate_no_ci_fallback "no tests ran" gate_run "$G"; fi
  if selected gate_crlf; then
    G=$(make_gate "$W/g_crlf" "$H"); sed -i 's/$/\r/' "$G"; want gate_crlf "CR line endings" gate_run "$G"; fi
  if selected gate_ci_via_env; then
    # a hand-written gate=ci file must not stand in for a real CI run
    mkdir -p "$W/g_ci"; printf 'gate=ci\ncommit=%s\nci_conclusion=success\nci_run=1\n' "$H" > "$W/g_ci/release-gate.txt"
    want gate_ci_via_env "must be a local gate report" gate_run "$W/g_ci/release-gate.txt"; fi
  if selected gate_empty_env; then
    want gate_empty_env "set but empty" gate_run ""; fi
  rm -rf "$W"
}

suite() { run_check_cases; run_manifest_cases; run_build_cases; }

# ---------- mutants: each breaks one check; the named cases must go red ----------
mutants() {
  local M; M=$(winpath "$(mktemp -d)")
  local -a names=(no_base_check no_signer_check no_cert_pin no_sha_check no_key_gate no_key_trap no_count_check no_demo_sums
                  no_build_format no_build_match no_gate_sha no_gate_exit no_gate_partial no_gate_in_stage
                  no_manifest_call)
  local -a cases=("base_href_root" "debug_apk imposter_key" "imposter_key" "sha_file_wrong" "no_key no_key_bad_path"
                  "key_removed_after_fail" "apk_missing" "demo_file_changed"
                  "build_empty build_not_hex build_full_sha build_two_lines build_no_newline build_crlf" "build_mismatch"
                  "gate_other_sha gate_short_sha stage_gate_other_sha" "gate_analyze_exit1 gate_test_exit1"
                  "gate_partial_run" "stage_gate_missing stage_gate_other_sha" "old_version_code")
  local -a seds=(
    's#grep -q .<base href="/demo/">. "\$1/index.html" || die#true || die#'
    's|^check_apk_signer() {.*|&\n  echo "$SIGNER_DN"; return 0|'
    's|\[ "\$n_sha" = "\$n_dn" \] && \[ "\$n_sha" = "\$n_sha_ok" \]|true|'
    's#\[ "\$want" = "\$got" \] || die "sha256 mismatch#true || die "sha256 mismatch#'
    's#|| die "no release key#|| echo "skip: no release key#'
    "s|trap 'rm -f \"\$KEYP\"' EXIT|:|"
    's#die "eksperty/files must hold exactly#true "x#'
    's#^  ( cd "\$d/demo" && sha256sum -c#  true || ( cd "$d/demo" \&\& sha256sum -c#'
    's#|| die "\$f must be one line#|| true "#'
    's#|| die "\$f says#|| true "#'
    's#\[ "\$c" = "\$sha" \] || die "release gate is for commit#true || die "x#'
    's#\[ "\$(gate_val "\$g" \(analyze\|test\)_exit)" = 0 \]#true#'
    's#\[ "\$(gate_val "\$g" test_cmd)" = "flutter test" \]#true#'
    's#^  check_gate "\$d/\$GATE_NAME" "\$sha"#  :#'
    's#^    check_manifest "\$f"$#    :#'
  )
  # check_manifest.sh re-checks the signature (a second layer). Mutants test this script's own checks,
  # so they run against a pass-through check_manifest; only no_manifest_call needs the real one.
  mkdir -p "$M/tool"; printf '#!/usr/bin/env bash\nexit 0\n' > "$M/tool/check_manifest.sh"
  local i rc=0 m
  for i in "${!names[@]}"; do
    m="$M/${names[$i]}.sh"
    sed "${seds[$i]}" "$SCRIPT" > "$m"
    if cmp -s "$m" "$SCRIPT"; then echo "BROKEN MUTANT  ${names[$i]} (sed matched nothing)"; rc=1; continue; fi
    local td="$M/tool"; [ "${names[$i]}" = no_manifest_call ] && td="$FINNI_TOOL_DIR"
    out=$(STAGE_SCRIPT="$m" FINNI_TOOL_DIR="$td" FX_DIR="$FX" ONLY="${cases[$i]}" bash "$0" 2>&1)
    local red=1 c
    for c in ${cases[$i]}; do grep -q "^FAIL  $c " <<<"$out" || red=0; done
    if [ $red -eq 1 ]; then echo "KILLED    ${names[$i]}  -> red: ${cases[$i]}"
    else echo "SURVIVED  ${names[$i]}  (suite stayed green on: ${cases[$i]})"; rc=1; fi
    grep '^FAIL' <<<"$out" | sed 's/^/          /'
  done
  rm -rf "$M"
  return $rc
}

prepare_fixtures
if [ "${1:-}" = "--mutants" ]; then
  mutants; rc=$?
  [ -z "${FX_DIR:-}" ] && rm -rf "$FX"
  exit $rc
fi
suite
echo "---- failed: $FAILED${FAILED_NAMES:+ ($FAILED_NAMES )}"
[ -z "${FX_DIR:-}" ] && rm -rf "$FX"
exit $FAILED
