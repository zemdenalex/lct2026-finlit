#!/usr/bin/env bash
# export_expert_repo.sh — build a clean tree for the separate expert repository.
#
# Usage:
#   tools/export_expert_repo.sh <target-dir> [--ref <git-ref>] [--verify-dir <dir>]
#                               [--no-verify] [--apk] [--force]
#
#   <target-dir>     where the clean tree goes; must be empty or absent
#                    (or a previous export of this script, with --force)
#   --ref <ref>      what to export (default: HEAD). Only COMMITTED files are
#                    exported: the tree comes from `git archive`, so a local
#                    key.properties, build/ or .dart_tool can never leak.
#   --verify-dir     where the throwaway verification copy goes
#                    (default: <target-dir>-verify). Must be an ASCII path:
#                    Flutter's analysis server crashes on Cyrillic paths.
#   --no-verify      skip `flutter pub get && flutter analyze && flutter test`
#   --apk            also run `flutter build apk --release` in the verify copy
#                    (debug-signed without key.properties; slow the first time)
#   --force          allow overwriting a target/verify dir made by this script
#
# Flutter: `flutter` from PATH, or set FLUTTER_BIN=/path/to/flutter/bin.
# Details and the list of what goes in and what stays out:
# tools/export_expert_repo.md
#
# Exit codes: 0 ok · 1 a check failed · 2 usage or environment error.

set -euo pipefail

# ───────────────────────────── what goes in ─────────────────────────────
# Paths relative to the repo root. Everything else stays out.
INCLUDE=(
  app
  content
  assets
  docs/sdacha
  docs/design-system.md
  docs/design/variants
  docs/Питомец-Финни-сопроводительная-документация.docx
  .github/workflows/ci.yml
  .gitignore
)
# Optional: exported when present in the ref, skipped (with a warning) when absent.
# The changelog lands at the export root: CHANGELOG.md from the repo root if it exists,
# otherwise docs/CHANGELOG.md is copied to the root.
CHANGELOG_SRC=(CHANGELOG.md docs/CHANGELOG.md)
# Excluded even though they sit under an included path.
EXCLUDE=(
  assets/gen-test
)
# The expert README is generated from this file (links rewritten to the root).
README_SRC=docs/sdacha/01-readme.md
# Must NOT exist in the export — checked after extraction.
MUST_BE_ABSENT=(
  survey tools docs/research docs/game docs/prompts assets/gen-test
  CLAUDE.md CONCEPT.md tool
)
# Text that must never appear in the export (grep -E, case-insensitive).
FAIL_PATTERNS='H004|archifex|opros\.|\?k=|BEGIN [A-Z ]*PRIVATE KEY|(store|key)Password=[^<[:space:]]|finni-back|front2|front-choices|claude-tools|E:/Projects|USERNAME:-zd'
# The public web demo and the expert page (no key, /demo/ and /eksperty/ only) are the archifex addresses allowed.
ALLOWED_LINK='finni\.archifex\.space/(demo|eksperty)/'
# Files that must never appear in the export.
FAIL_FILES=(-name key.properties -o -name '*.jks' -o -name '*.p12' -o -name '*.keystore'
            -o -name '*.pem' -o -name '.env' -o -name 'local.properties')

# ───────────────────────────── arguments ─────────────────────────────
TARGET=""
REF="HEAD"
VERIFY_DIR=""
DO_VERIFY=1
DO_APK=0
FORCE=0
MARKER=".export-source"

usage() { sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --ref) REF="${2:?--ref needs a value}"; shift 2 ;;
    --verify-dir) VERIFY_DIR="${2:?--verify-dir needs a value}"; shift 2 ;;
    --no-verify) DO_VERIFY=0; shift ;;
    --apk) DO_APK=1; shift ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage ;;
    -*) echo "unknown option: $1" >&2; usage ;;
    *) [ -z "$TARGET" ] || { echo "only one target dir" >&2; usage; }; TARGET="$1"; shift ;;
  esac
done
[ -n "$TARGET" ] || usage
[ -n "$VERIFY_DIR" ] || VERIFY_DIR="${TARGET%/}-verify"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
COMMIT="$(git -C "$ROOT" rev-parse --verify "$REF^{commit}")" || { echo "bad ref: $REF" >&2; exit 2; }
SHORT="$(git -C "$ROOT" rev-parse --short "$COMMIT")"

FAILS=0
fail() { echo "  ✗ $*"; FAILS=$((FAILS + 1)); }
ok()   { echo "  ✓ $*"; }
warn() { echo "  ⚠ $*"; }
step() { echo; echo "== $*"; }

# A directory is ours to replace only if it is empty, absent, or carries our marker.
prepare_dir() {
  local d="$1"
  if [ -e "$d" ] && [ -n "$(ls -A "$d" 2>/dev/null)" ]; then
    if [ "$FORCE" = 1 ] && [ -f "$d/$MARKER" ]; then
      rm -rf "$d"
    else
      echo "refusing: $d is not empty (use --force only for a previous export of this script)" >&2
      exit 2
    fi
  fi
  mkdir -p "$d"
}

# ───────────────────────────── 1. extract ─────────────────────────────
step "Export $REF ($SHORT) → $TARGET"
for p in "${INCLUDE[@]}"; do
  git -C "$ROOT" cat-file -e "$COMMIT:$p" 2>/dev/null || { echo "missing in $REF: $p" >&2; exit 2; }
done
prepare_dir "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

PATHSPEC=("${INCLUDE[@]}")
for e in "${EXCLUDE[@]}"; do PATHSPEC+=(":(exclude)$e"); done
git -C "$ROOT" archive --format=tar "$COMMIT" -- "${PATHSPEC[@]}" | tar -x -C "$TARGET"
printf 'exported from %s (%s)\nref: %s\n' "$(git -C "$ROOT" remote get-url origin 2>/dev/null || echo local)" "$COMMIT" "$REF" > "$TARGET/$MARKER"
ok "$(find "$TARGET" -type f | wc -l | tr -d ' ') files"

# ───────────────────────────── 1b. CHANGELOG (optional) ─────────────────────────────
step "CHANGELOG.md"
changelog=""
for c in "${CHANGELOG_SRC[@]}"; do
  if git -C "$ROOT" cat-file -e "$COMMIT:$c" 2>/dev/null; then changelog="$c"; break; fi
done
if [ -n "$changelog" ]; then
  git -C "$ROOT" show "$COMMIT:$changelog" > "$TARGET/CHANGELOG.md"
  ok "CHANGELOG.md ← $changelog"
else
  warn "no CHANGELOG.md or docs/CHANGELOG.md in $REF: exported without a changelog"
fi

# ───────────────────────────── 2. README ─────────────────────────────
# 01-readme.md is written with links relative to docs/sdacha/. At the root:
#   ](../../x)  → ](x)            (repo-root paths)
#   ](x)        → ](docs/sdacha/x) (sibling submission docs)
# External links, anchors and absolute paths are left alone.
step "README.md ← $README_SRC"
# One pass, so a link rewritten by the first rule is not touched by the second.
perl -pe '
  s{\]\(([^)\s]+)\)}{
    my $t = $1;
    if    ($t =~ m{^\.\./\.\./(.*)}s)                  { "]($1)" }
    elsif ($t =~ m{^(?:https?:|mailto:|\#|/|\.\./)})   { "]($t)" }
    else                                               { "](docs/sdacha/$t)" }
  }ge;
' "$TARGET/$README_SRC" > "$TARGET/README.md"
ok "README.md written"

# ───────────────────────────── 3. LICENSES ─────────────────────────────
step "LICENSES/"
mkdir -p "$TARGET/LICENSES"
cp "$TARGET"/app/finlit/assets/fonts/OFL-*.txt "$TARGET/LICENSES/"
cat > "$TARGET/LICENSES/README.md" <<'EOF'
# Лицензии сторонних компонентов

Полный перечень — [docs/sdacha/12-storonnie-komponenty.md](../docs/sdacha/12-storonnie-komponenty.md):
библиотеки, шрифты, изображения (включая сгенерированные ИИ, с сервисом и моделью), звуки.

| Файл | Что |
|---|---|
| `OFL-Onest.txt` | SIL Open Font License 1.1 — шрифт Onest (он же лежит в сборке, `app/finlit/assets/fonts/`) |
| `OFL-Unbounded.txt` | SIL Open Font License 1.1 — шрифт Unbounded |
| `pub-deps.txt` | Дерево Dart-зависимостей с версиями (`flutter pub deps --style=compact`), снятое при экспорте |

Тексты лицензий Dart-пакетов Flutter показывает сам: в приложении — «Настройки → Лицензии».
EOF
ok "fonts' OFL texts + LICENSES/README.md"

# ───────────────────────────── 4. checks ─────────────────────────────
step "Checks"

for p in "${MUST_BE_ABSENT[@]}"; do
  [ ! -e "$TARGET/$p" ] || fail "must not be exported: $p"
done
ok "excluded paths absent"

bad_files="$(cd "$TARGET" && find . -type f \( "${FAIL_FILES[@]}" \) | head -20)"
[ -z "$bad_files" ] && ok "no key/env files" || fail "key/env files found:"$'\n'"$bad_files"

bad_text="$(cd "$TARGET" && grep -rIniE "$FAIL_PATTERNS" . --exclude="$MARKER"   | sed -E "s#https?://$ALLOWED_LINK[^ )]*##g" | grep -iE "$FAIL_PATTERNS" | head -20 || true)"
[ -z "$bad_text" ] && ok "no secrets or internal markers (H004, site/survey links, keys)" \
  || fail "forbidden text:"$'\n'"$bad_text"

# Relative links in every exported .md must resolve inside the export.
broken=0
while IFS= read -r md; do
  dir="$(dirname "$md")"
  # strip fenced code blocks, then take ](target) links
  while IFS= read -r link; do
    target="${link%%#*}"
    target="${target%% *}"
    [ -z "$target" ] && continue
    case "$target" in http:*|https:*|mailto:*|/*) continue ;; esac
    if [ ! -e "$dir/$target" ]; then
      echo "    broken: ${md#"$TARGET"/} → $link"
      broken=$((broken + 1))
    fi
  done < <(awk '/^```/{f=!f; next} !f' "$md" | grep -oE '\]\([^)[:space:]]+' | sed 's/^](//')
done < <(find "$TARGET" -name '*.md' -not -path '*/.dart_tool/*')
[ "$broken" = 0 ] && ok "all relative .md links resolve" || fail "$broken broken .md link(s)"

# Code comments may mention team docs that are not exported. Not fatal, but visible.
dangling="$(cd "$TARGET" && grep -rhoIE 'docs/[A-Za-z0-9_./-]+\.md' app content assets 2>/dev/null | sort -u \
  | while read -r d; do [ -e "$d" ] || echo "$d"; done)"
if [ -n "$dangling" ]; then
  warn "$(echo "$dangling" | wc -l | tr -d ' ') team-doc path(s) mentioned in code/content comments are not in the export (not fatal):"
  echo "$dangling" | head -8 | sed 's/^/      /'
fi

# ───────────────────────────── 5. verify ─────────────────────────────
if [ "$DO_VERIFY" = 1 ] && [ "$FAILS" = 0 ]; then
  step "Verify in a fresh copy → $VERIFY_DIR"
  if printf '%s' "$VERIFY_DIR" | LC_ALL=C grep -q '[^ -~]'; then
    echo "refusing: verify dir has non-ASCII characters; Flutter's analyzer crashes on them" >&2
    exit 2
  fi
  FLUTTER="flutter"
  [ -n "${FLUTTER_BIN:-}" ] && FLUTTER="$FLUTTER_BIN/flutter"
  command -v "$FLUTTER" >/dev/null || { echo "flutter not found (PATH or FLUTTER_BIN)" >&2; exit 2; }
  prepare_dir "$VERIFY_DIR"
  VERIFY_DIR="$(cd "$VERIFY_DIR" && pwd)"
  cp -R "$TARGET"/. "$VERIFY_DIR"/
  echo "  $("$FLUTTER" --version 2>/dev/null | head -1)"
  LOG="$VERIFY_DIR/.verify.log"
  (
    cd "$VERIFY_DIR/app/finlit"
    run() { echo "  \$ flutter $*"; "$FLUTTER" "$@" >>"$LOG" 2>&1; }
    run pub get || { echo "  ✗ pub get (see $LOG)"; exit 1; }
    run analyze || { echo "  ✗ analyze (see $LOG)"; tail -20 "$LOG"; exit 1; }
    run test || { echo "  ✗ test (see $LOG)"; tail -30 "$LOG"; exit 1; }
    if [ "$DO_APK" = 1 ]; then
      run build apk --release || { echo "  ✗ build apk (see $LOG)"; tail -30 "$LOG"; exit 1; }
    fi
    "$FLUTTER" pub deps --style=compact > "$TARGET/LICENSES/pub-deps.txt" 2>/dev/null || true
  ) || FAILS=$((FAILS + 1))
  if [ "$FAILS" = 0 ]; then
    ok "pub get · analyze · test$([ "$DO_APK" = 1 ] && echo ' · build apk') passed"
    last="$(grep -aoE '\+[0-9]+( ~[0-9]+)?: All tests passed!' "$LOG" | tail -1 || true)"
    [ -n "$last" ] && ok "tests: $last"
    grep -aE '^No issues found' "$LOG" | tail -1 | sed 's/^/  ✓ analyze: /' || true
  fi
elif [ "$DO_VERIFY" = 1 ]; then
  warn "verification skipped: fix the failed checks first"
fi

echo
if [ "$FAILS" = 0 ]; then
  echo "OK: $TARGET is ready. Next: git init there, commit, create the repo (Denis)."
  exit 0
fi
echo "FAILED: $FAILS check(s). Nothing to publish from $TARGET yet."
exit 1
