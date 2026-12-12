#!/usr/bin/env bash
#
# check-public.sh: proves that the public edition, Kessik, holds nothing personal (design 8.1).
#
#   scripts/check-public.sh                  scan the sources the public target compiles
#   scripts/check-public.sh --app PATH       ...and every file in a built public Kessik.app
#   scripts/check-public.sh --require-words  fail unless the personal words file is there,
#                                            readable and not empty (every real archive)
#   scripts/check-public.sh --generic-only   skip the personal words on purpose (Debug builds)
#   scripts/check-public.sh --wide           ...and the tests and scripts as well (report only:
#                                            they are not in the public build)
#   scripts/check-public.sh --self-test      plant strings in synthetic copies and prove each
#                                            one makes the check fail, and that a clean copy passes
#   scripts/check-public.sh --build-phase    the run-script phase of the Kessik target (below)
#   scripts/check-public.sh --test-strings-only --app PATH
#                                            only the test-only strings, for a Release build of
#                                            either edition (Kessik Home holds personal words)
#
# It exits 0 when the scan is clean, 1 on a hit, 2 on a usage or setup error.
#
# The deny list has two parts:
#   1. Generic patterns, committed here: a real home folder (/Users/<name>), the home agent, the
#      home server, the job event spool, and a Tailscale name other than the documented examples.
#   2. Personal words, one per line, in Config/personal-words.txt. That file must be git-ignored,
#      and the check refuses to run while git would track it. KESSIK_PERSONAL_WORDS names another
#      file (the self test uses this). Lines that start with # are comments. A word matches
#      anywhere, without regard to case: "zach" also catches "zachs-mini.local". A false hit
#      fails safe.
#
# A built app must also hold none of the test-only strings (the UI test mode and its traces, which
# are inside #if DEBUG).
#
# The public sources are Kessik/ without Kessik/Features/Assistant (the exclusion in project.yml),
# Remote/Sources/RemoteWire and release-notes.json. With --app, every file in the bundle is read
# with strings, and a file that cannot be read is an error, not a pass.
#
# Build phase: in Release it scans the built app with --require-words. The setting
# KESSIK_SKIP_PERSONAL_WORDS=YES (only `scripts/archive.sh --check-only` sets it, and only when
# there is no words file) drops the words half and says so. In any other configuration it runs
# the self test and the generic scan of the sources.

set -euo pipefail

ROOT="${KESSIK_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# Paths under Kessik/ that only Kessik Home compiles. Keep in step with the Kessik target's
# excludes in project.yml.
HOME_ONLY=("Kessik/Features/Assistant")

# Generic patterns (extended regular expressions).
#   /Users/<name>  a real home folder. /Users/me, /Users/you and similar placeholders pass, and so
#                  does /Users/Shared alone; the home-agent pattern catches the path under it.
#   ts.net         a Tailscale name whose tailnet is not one of the documented examples
#                  (mac.tailnet.ts.net, my-mac.tailnet-name.ts.net, studio.example.ts.net).
GENERIC=(
  '/Users/[A-Za-z0-9._-]+'
  'home-agent'
  'home-server'
  'job-event'
  '[A-Za-z0-9-]+\.ts\.net'
)
ALLOWED_USERS='^/Users/(me|you|user|username|name|example|Shared)$'
ALLOWED_TAILNETS='^(tailnet|tailnet-name|example)\.ts\.net$'
# Exact strings that third-party packages compile in. They name their authors' machines, not the
# owner's. Each entry says where it comes from.
KNOWN_THIRD_PARTY=(
  '/Users/miguel'   # SwiftTerm: a debug dump folder in its terminal code
)

# Type names from the Kessik Home only code. One of them in the public binary means the source
# exclusion stopped working.
HOME_SYMBOLS=('AssistantLink' 'AssistantView' 'JobStart' 'HandoffCardView')

# Strings of the UI test mode and its traces. One of them in a built app means test code reached a
# Release build. An optimized build keeps a string of 15 bytes or fewer inside its instructions,
# where strings(1) does not see it. So test code that must be caught holds one of these inside a
# longer string, as UITestMode.prepare() does.
TEST_STRINGS=('KessikUITest' 'KessikFixture' 'ui-trace' 'MotionTrace')

usage() { sed -n '3,19p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
die2() { printf 'check-public: %s\n' "$*" >&2; exit 2; }

APP="" WIDE=0 SELFTEST=0 REQUIRE_WORDS=0 GENERIC_ONLY=0 BUILD_PHASE=0 TEST_ONLY=0
while (( $# )); do
  case "$1" in
    --app) APP="${2:?--app needs a path}"; shift 2 ;;
    --wide) WIDE=1; shift ;;
    --require-words) REQUIRE_WORDS=1; shift ;;
    --generic-only) GENERIC_ONLY=1; shift ;;
    --self-test) SELFTEST=1; shift ;;
    --build-phase) BUILD_PHASE=1; shift ;;
    --test-strings-only) TEST_ONLY=1; shift ;;
    -h|--help) usage ;;
    *) printf 'check-public: no option %s\n' "$1" >&2; usage ;;
  esac
done
(( REQUIRE_WORDS && GENERIC_ONLY )) && die2 "--require-words and --generic-only cannot be used together"

# One temporary folder for the whole run, removed on exit.
TMPD="$(mktemp -d)"
trap 'chmod -R u+rwx "$TMPD" 2>/dev/null; rm -rf "$TMPD"' EXIT

# Reads the personal words into WORDS. The file is read with cat into a variable, so a read
# failure stops the run (a failure inside a process substitution would go unseen).
WORDS=()
# The shortest string the app scan reads: 4, or the shortest personal word if that is shorter.
MIN_LEN=4
load_words() {
  local file="${KESSIK_PERSONAL_WORDS:-$ROOT/Config/personal-words.txt}" content line
  if (( GENERIC_ONLY )); then
    printf '    personal words SKIPPED (--generic-only): only the generic half ran\n'
    return 0
  fi
  if [[ ! -e "$file" ]]; then
    (( REQUIRE_WORDS )) && die2 "no personal words file at $file (--require-words)"
    printf '    personal words SKIPPED: no file at %s. Only the generic half ran.\n' "$file"
    return 0
  fi
  if [[ -z "${KESSIK_PERSONAL_WORDS:-}" ]] && git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 \
     && ! git -C "$ROOT" check-ignore -q "$file"; then
    die2 "$file is not git-ignored. Add \"Config/personal-words.txt\" to .gitignore first."
  fi
  [[ -f "$file" && -r "$file" ]] || die2 "cannot read the personal words file $file"
  # A NUL byte (UTF-16 has one in every ASCII character) or bytes that are not UTF-8 would make
  # every word silently miss. Refuse them. A UTF-8 byte order mark is dropped, or it would glue
  # itself to the first word.
  local nuls
  nuls="$(LC_ALL=C tr -cd '\000' < "$file" | wc -c | tr -d ' ')" || die2 "cannot read the personal words file $file"
  (( nuls == 0 )) || die2 "the personal words file $file holds NUL bytes (UTF-16?). Save it as UTF-8."
  iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1 || die2 "the personal words file $file is not valid UTF-8"
  if [[ "$(head -c 3 -- "$file" | od -An -tx1 | tr -d ' \n')" == efbbbf ]]; then
    content="$(tail -c +4 -- "$file")" || die2 "cannot read the personal words file $file"
  else
    content="$(cat -- "$file")" || die2 "cannot read the personal words file $file"
  fi
  while IFS= read -r line; do
    line="${line%%#*}"
    line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    [[ -n "$line" ]] && WORDS+=("$line")
  done <<< "$content"
  if (( ${#WORDS[@]} == 0 )); then
    (( REQUIRE_WORDS )) && die2 "the personal words file $file holds no words (--require-words)"
    printf '    personal words SKIPPED: %s holds no words. Only the generic half ran.\n' "$file"
    return 0
  fi
  local w
  for w in "${WORDS[@]}"; do (( ${#w} < MIN_LEN )) && MIN_LEN=${#w}; done
  printf '    %d personal words\n' "${#WORDS[@]}"
}

# The public source files, one per line.
public_sources() {
  local prune=() p
  for p in "${HOME_ONLY[@]}"; do prune+=(-path "$ROOT/$p" -prune -o); done
  find "$ROOT/Kessik" "${prune[@]}" -type f -print
  find "$ROOT/Remote/Sources/RemoteWire" -type f -print
  printf '%s\n' "$ROOT/release-notes.json"
}

# Symlinks are refused: find -type f skips them, so a linked file would never be read.
no_symlinks() {
  local where="$1" links; shift
  links="$(find "$@" -type l -print 2>/dev/null || true)"
  [[ -z "$links" ]] || { printf '    SYMLINK  %s\n' $links >&2; die2 "symlinks in $where; the scan cannot follow them"; }
}

# Image and font files are the only binary files a public source folder may hold; the source scan
# skips them (the app scan skips them too, see scan_app). Any other file that grep calls binary,
# such as a UTF-16 source file, cannot be scanned as text and is refused.
check_source_files() {
  local file bad=0
  no_symlinks "the public sources" "$ROOT/Kessik" "$ROOT/Remote/Sources/RemoteWire" "$ROOT/release-notes.json"
  while IFS= read -r file; do
    [[ -s "$file" ]] || continue
    case "$file" in *.png|*.PNG|*.jpg|*.jpeg|*.ttf|*.otf) continue ;; esac
    if ! grep -Iq '' "$file" 2>/dev/null; then
      printf '    NOT TEXT  %s\n' "${file#"$ROOT"/}" >&2
      bad=1
    fi
  done < <(public_sources)
  (( bad == 0 )) || die2 "public source files are binary or not UTF-8 text (UTF-16?); the scan cannot read them"
}

wide_sources() {
  find "$ROOT/KessikTests" "$ROOT/scripts" -type f ! -name 'check-public.sh' -print
}

known_third_party() {
  local known
  for known in "${KNOWN_THIRD_PARTY[@]}"; do [[ "$1" == "$known" ]] && return 0; done
  return 1
}

HITS=0
report() { HITS=$((HITS + 1)); printf '    HIT  %s\n' "$1"; }

# Scans text lines on stdin, labelled $1. Each line is "file:line:text" or "file: string".
# Input comes by redirection, never from a pipe: a pipe runs this in a subshell and loses HITS.
#
# The input goes to a file, and bash only ever reads grep -o output ("line:match", short). Strings
# of a Release binary hold lines of megabytes, and bash 3.2 crashed reading one (exit 133).
scan_lines() {
  local label="$1" pattern n match word last all="$TMPD/scan-$1" hits="$TMPD/hits-$1"
  cat > "$all"
  [[ -s "$all" ]] || return 0
  for pattern in "${GENERIC[@]}"; do
    grep -noE -- "$pattern" "$all" > "$hits" || true
    while IFS=: read -r n match; do
      [[ -n "$match" ]] || continue
      if [[ "$pattern" == '/Users/'* && "$match" =~ $ALLOWED_USERS ]]; then continue; fi
      if [[ "$label" == app ]] && known_third_party "$match"; then continue; fi
      # The pattern takes only the label before .ts.net, the tailnet's own name.
      if [[ "$pattern" == *'ts\.net' && "$match" =~ $ALLOWED_TAILNETS ]]; then continue; fi
      report "$label: '$match' in: $(context "$all" "$n")"
    done < "$hits"
  done
  if (( ${#WORDS[@]} )); then
    for word in "${WORDS[@]}"; do
      grep -noiF -- "$word" "$all" > "$hits" || true
      last=""
      while IFS=: read -r n match; do
        [[ -n "$n" && "$n" != "$last" ]] || continue
        last="$n"
        report "$label: personal word '$word' in: $(context "$all" "$n")"
      done < "$hits"
    done
  fi
  return 0
}

# The first 160 characters of line $2 of file $1, for a report.
context() {
  awk -v n="$2" 'NR == n { print substr($0, 1, 160); exit }' "$1" | LC_ALL=C tr -cd '[:print:]'
}

# Prints "file:line:text" for every text file named on stdin. -I skips binary files here; the
# --app scan reads binaries with strings.
text_lines() {
  local file
  while IFS= read -r file; do
    [[ -f "$file" ]] || continue
    grep -InH '' "$file" 2>/dev/null | sed "s|^$ROOT/||" || true
  done
}

# Reads the strings of a built app into $TMPD/strings, one "file: string" per line. Every file must
# be readable, and the main executable must be there.
read_app() {
  local app="$1" exe file rel list out bad=0
  [[ -d "$app" ]] || die2 "no app at $app"
  printf '==> Scanning the built app %s\n' "$app"
  [[ -r "$app/Info.plist" ]] || die2 "no readable Info.plist in $app"
  exe="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist" 2>/dev/null)" \
    || die2 "Info.plist in $app names no CFBundleExecutable"
  [[ -n "$exe" && -f "$app/$exe" && -r "$app/$exe" ]] || die2 "the main executable $app/$exe is missing or unreadable"

  no_symlinks "the app" "$app"
  # Every file is read, Frameworks/ included. Fonts and raster images (png, jpg) are skipped:
  # they are compressed pixel or glyph data, so their bytes make chance words (a font held "ZACh")
  # and cannot carry readable text; the source scan reads the same files' names and the code.
  list="$TMPD/files" out="$TMPD/strings"
  find "$app" -type f \
    ! -iname '*.ttf' ! -iname '*.otf' ! -iname '*.png' ! -iname '*.jpg' ! -iname '*.jpeg' \
    -print > "$list" 2>"$TMPD/find.err" || { cat "$TMPD/find.err" >&2; die2 "cannot list every file in $app"; }
  : > "$out"
  while IFS= read -r file; do
    rel="${file#"$app"/}"
    if [[ ! -r "$file" ]] || ! strings -a -n "$MIN_LEN" "$file" > "$TMPD/one" 2>/dev/null; then
      printf '    UNREADABLE  %s\n' "$rel" >&2
      bad=1
      continue
    fi
    sed "s|^|$rel: |" "$TMPD/one" >> "$out"
  done < "$list"
  (( bad )) && die2 "files in $app cannot be read, so the scan cannot pass"
  return 0
}

# Reports each of the strings "$2..." that the app holds, as a $1.
scan_app_for() {
  local what="$1" word found; shift
  for word in "$@"; do
    found="$(grep -F -- "$word" "$TMPD/strings" | head -1 | cut -d: -f1 || true)"
    [[ -n "$found" ]] && report "app: $what '$word' in $found"
  done
  return 0
}

# Scans a built public app.
scan_app() {
  read_app "$1"
  scan_lines "app" < "$TMPD/strings"
  scan_app_for "Kessik Home code" "${HOME_SYMBOLS[@]}"
  scan_app_for "test-only string" "${TEST_STRINGS[@]}"
}

run_test_strings_check() {
  [[ -n "$APP" ]] || die2 "--test-strings-only needs --app PATH"
  read_app "$APP"
  scan_app_for "test-only string" "${TEST_STRINGS[@]}"
  if (( HITS )); then
    printf 'check-public: FAILED, %d test-only strings in the app.\n' "$HITS" >&2
    return 1
  fi
  printf 'check-public: clean. The app holds none of the test-only strings.\n'
}

run_check() {
  printf '==> Loading the deny list\n'
  load_words
  printf '==> Scanning the public sources\n'
  check_source_files
  scan_lines "source" < <(public_sources | text_lines)
  [[ -n "$APP" ]] && scan_app "$APP"
  local public_hits=$HITS
  if (( WIDE )); then
    printf '==> Scanning tests and scripts (not in the public build; report only)\n'
    scan_lines "wide" < <(wide_sources | text_lines)
    printf '    %d hits outside the public build\n' $((HITS - public_hits))
  fi
  if (( public_hits )); then
    printf 'check-public: FAILED, %d hits in the public build.\n' "$public_hits" >&2
    return 1
  fi
  printf 'check-public: clean. The public build holds none of the deny list.\n'
}

# Makes a minimal app bundle at $1 whose executable holds the text $2.
fake_app() {
  mkdir -p "$1"
  plutil -create xml1 "$1/Info.plist"
  plutil -insert CFBundleExecutable -string Fake "$1/Info.plist"
  printf '%s\n' "$2" > "$1/Fake"
}

# Runs the check under test (this script, or CHECK_PUBLIC_UNDER_TEST to prove an older copy
# fails these cases) and compares its exit code with the one it must give.
SELF_FAILS=0
expect() {
  local want="$1" what="$2" rc; shift 2
  set +e
  "$@" >/dev/null 2>&1
  rc=$?
  set -e
  if (( rc == want )); then
    printf '    ok    exit %d  %s\n' "$rc" "$what"
  else
    printf '    FAIL  exit %d, must be %d  %s\n' "$rc" "$want" "$what"
    SELF_FAILS=$((SELF_FAILS + 1))
  fi
}

# Builds synthetic source trees and apps in a temporary folder and checks every case.
self_test() {
  local check="${CHECK_PUBLIC_UNDER_TEST:-$0}" tmp="$TMPD/self" words plant
  mkdir -p "$tmp/Kessik/App" "$tmp/Kessik/Features/Assistant" "$tmp/Remote/Sources/RemoteWire"
  printf 'let name = "Kessik"\n' > "$tmp/Kessik/App/Clean.swift"
  # Kessik Home only code may hold anything; the check must not read it.
  printf 'let path = "/Users/Shared/home-agent"\nlet who = "plantedperson"\n' \
    > "$tmp/Kessik/Features/Assistant/Home.swift"
  printf 'enum Wire {}\n' > "$tmp/Remote/Sources/RemoteWire/Wire.swift"
  printf '{"versions":[]}\n' > "$tmp/release-notes.json"
  words="$tmp/words.txt"
  printf '# synthetic\nplantedperson\n' > "$words"
  local run=(env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$words" "$check")

  printf '==> Self test (%s)\n' "$check"
  expect 0 "a clean copy passes" "${run[@]}" --require-words
  for plant in 'let who = "PlantedPerson"' 'let host = "plantedpersons-mini.local"' \
               'let host = "box.tail1234.ts.net"' 'let dir = "/Users/somebody/Developer"' \
               'let spool = "job-event"'; do
    printf '%s\n' "$plant" > "$tmp/Kessik/App/Planted.swift"
    expect 1 "fails on the plant $plant" "${run[@]}"
  done
  rm -f "$tmp/Kessik/App/Planted.swift"

  # Personal words must not fail open.
  expect 2 "--require-words with no words file" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/missing.txt" "$check" --require-words
  printf '# only a comment\n\n' > "$tmp/empty.txt"
  expect 2 "--require-words with a words file that holds no words" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/empty.txt" "$check" --require-words
  printf 'plantedperson\n' > "$tmp/locked.txt"
  chmod 000 "$tmp/locked.txt"
  expect 2 "an unreadable words file" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/locked.txt" "$check"
  chmod 600 "$tmp/locked.txt"

  # The app scan must not fail open either.
  fake_app "$tmp/Clean.app" 'nothing personal here'
  expect 0 "a clean app passes" "${run[@]}" --require-words --app "$tmp/Clean.app"
  fake_app "$tmp/Planted.app" 'studio.tail9f2c.ts.net plantedperson'
  expect 1 "fails on a plant in the app executable" "${run[@]}" --app "$tmp/Planted.app"
  mkdir -p "$tmp/Empty.app"
  expect 2 "an empty app folder" "${run[@]}" --app "$tmp/Empty.app"
  fake_app "$tmp/Locked.app" 'nothing personal here'
  printf 'secret\n' > "$tmp/Locked.app/data.bin"
  chmod 000 "$tmp/Locked.app/data.bin"
  expect 2 "an app with an unreadable file" "${run[@]}" --app "$tmp/Locked.app"
  chmod 600 "$tmp/Locked.app/data.bin"

  # Test-only strings: the public app scan and the scan of either edition on its own.
  fake_app "$tmp/TestMode.app" '-KessikUITest'
  expect 1 "fails on a test-only string in the app" "${run[@]}" --app "$tmp/TestMode.app"
  expect 1 "--test-strings-only fails on a test-only string" "$check" --test-strings-only --app "$tmp/TestMode.app"
  fake_app "$tmp/Words.app" 'studio.tail9f2c.ts.net plantedperson'
  expect 0 "--test-strings-only reads no personal or generic words" "$check" --test-strings-only --app "$tmp/Words.app"
  expect 2 "--test-strings-only with no app" "$check" --test-strings-only

  # Encodings of the words file (audit 2, N7).
  printf '\357\273\277plantedperson\n' > "$tmp/bom.txt"
  printf 'let who = "PlantedPerson"\n' > "$tmp/Kessik/App/Planted.swift"
  expect 1 "a words file with a UTF-8 byte order mark still catches its first word" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/bom.txt" "$check" --require-words
  rm -f "$tmp/Kessik/App/Planted.swift"
  printf 'plantedperson\n' | iconv -f UTF-8 -t UTF-16 > "$tmp/utf16.txt"
  expect 2 "a UTF-16 words file" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/utf16.txt" "$check" --require-words
  printf 'planted\377person\n' > "$tmp/latin.txt"
  expect 2 "a words file that is not valid UTF-8" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/latin.txt" "$check" --require-words

  # Symlinks (N8).
  printf 'let who = "plantedperson"\n' > "$tmp/outside.swift"
  ln -s "$tmp/outside.swift" "$tmp/Kessik/App/Linked.swift"
  expect 2 "a symlink in the public sources" "${run[@]}"
  rm -f "$tmp/Kessik/App/Linked.swift"
  fake_app "$tmp/Linked.app" 'nothing personal here'
  mv "$tmp/Linked.app/Fake" "$tmp/Linked.bin"
  ln -s "$tmp/Linked.bin" "$tmp/Linked.app/Fake"
  expect 2 "a symlinked main executable in the app" "${run[@]}" --app "$tmp/Linked.app"

  # Short words (N9) and Frameworks/ (N10).
  printf 'qzxw\n' > "$tmp/short.txt"
  fake_app "$tmp/Short.app" 'qzxw'
  expect 1 "a four-letter word in the app" \
    env KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$tmp/short.txt" "$check" --app "$tmp/Short.app"
  fake_app "$tmp/Fw.app" 'nothing personal here'
  mkdir -p "$tmp/Fw.app/Frameworks/Dep.framework"
  printf 'built by plantedperson\n' > "$tmp/Fw.app/Frameworks/Dep.framework/Dep"
  expect 1 "a plant in Frameworks/" "${run[@]}" --app "$tmp/Fw.app"

  # A source file that is not UTF-8 text (N10).
  printf 'let who = "plantedperson"\n' | iconv -f UTF-8 -t UTF-16 > "$tmp/Kessik/App/Wide.swift"
  expect 2 "a UTF-16 source file" "${run[@]}"
  rm -f "$tmp/Kessik/App/Wide.swift"

  if (( SELF_FAILS )); then
    printf 'check-public: SELF TEST FAILED, %d cases.\n' "$SELF_FAILS" >&2
    return 1
  fi
  printf 'check-public: self test passed.\n'
}

# The run-script phase of the Kessik target. Xcode sets CONFIGURATION, TARGET_BUILD_DIR and
# WRAPPER_NAME.
build_phase() {
  local started=$SECONDS
  if [[ "${CONFIGURATION:-}" == Release ]]; then
    APP="${TARGET_BUILD_DIR:?}/${WRAPPER_NAME:?}"
    if [[ "${KESSIK_SKIP_PERSONAL_WORDS:-NO}" == YES ]]; then
      printf 'warning: check-public: personal words SKIPPED (KESSIK_SKIP_PERSONAL_WORDS=YES). This build is not cleared for the store.\n'
      GENERIC_ONLY=1
    else
      REQUIRE_WORDS=1
    fi
    run_check || return 1
  else
    self_test || return 1
    GENERIC_ONLY=1
    run_check || return 1
  fi
  printf 'check-public: build phase took %d s\n' $((SECONDS - started))
}

if (( BUILD_PHASE )); then
  build_phase
elif (( SELFTEST )); then
  self_test
elif (( TEST_ONLY )); then
  run_test_strings_check
else
  run_check
fi
