#!/usr/bin/env bash
#
# check-public.sh: proves that the public edition, Kessik, holds nothing personal (design 8.1).
#
#   scripts/check-public.sh                  scan the sources the public target compiles
#   scripts/check-public.sh --app PATH       ...and every file in a built public Kessik.app
#   scripts/check-public.sh --wide           ...and the tests and scripts as well (report only:
#                                            they are not in the public build)
#   scripts/check-public.sh --self-test      plant a personal string in a copy and prove the
#                                            check fails on it, then prove it passes without it
#
# It exits 0 when the scan is clean, 1 on a hit, 2 on a usage or setup error.
#
# The deny list has two parts:
#   1. Generic patterns, committed here: a real home folder (/Users/<name>), the home agent, the
#      home server, the job event spool, and a Tailscale name other than the documented examples.
#   2. Personal words, one per line, in Config/personal-words.txt. That file must be git-ignored,
#      and the check refuses to run while git would track it. KESSIK_PERSONAL_WORDS names another
#      file (the self test uses this). Lines that start with # are comments. Words match without
#      regard to case.
#
# The public sources are Kessik/ without Kessik/Features/Assistant (the exclusion in project.yml),
# Remote/Sources/RemoteWire and release-notes.json. With --app, a compiled file list in the build
# folder is not needed: every file in the bundle is read with strings.

set -euo pipefail

ROOT="${KESSIK_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# Paths under Kessik/ that only Kessik Home compiles. Keep in step with the Kessik target's
# excludes in project.yml.
HOME_ONLY=("Kessik/Features/Assistant")

# Generic patterns (extended regular expressions).
#   /Users/<name>  a real home folder. /Users/me, /Users/you and similar placeholders pass, and so
#                  does /Users/Shared alone; the home-agent pattern catches the path under it.
#   ts.net         a Tailscale name whose tailnet is not one of the documented examples
#                  (mac.tailnet.ts.net, my-mac.tailnet-name.ts.net).
GENERIC=(
  '/Users/[A-Za-z0-9._-]+'
  'home-agent'
  'home-server'
  'job-event'
  '[A-Za-z0-9-]+\.ts\.net'
)
ALLOWED_USERS='^/Users/(me|you|user|username|name|example|Shared)$'
ALLOWED_TAILNETS='^(tailnet|tailnet-name)\.ts\.net$'
# Exact strings that third-party packages compile in. They name their authors' machines, not the
# owner's. Each entry says where it comes from.
KNOWN_THIRD_PARTY=(
  '/Users/miguel'   # SwiftTerm: a debug dump folder in its terminal code
)

# Type names from the Kessik Home only code. One of them in the public binary means the source
# exclusion stopped working.
HOME_SYMBOLS=('AssistantLink' 'AssistantView' 'JobStart' 'HandoffCardView')

usage() { sed -n '3,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

APP="" WIDE=0 SELFTEST=0
while (( $# )); do
  case "$1" in
    --app) APP="${2:?--app needs a path}"; shift 2 ;;
    --wide) WIDE=1; shift ;;
    --self-test) SELFTEST=1; shift ;;
    -h|--help) usage ;;
    *) printf 'check-public: no option %s\n' "$1" >&2; usage ;;
  esac
done

# Reads the personal words into WORDS. A missing file is allowed (a fresh clone has none), but a
# words file that git would commit is a setup error: the words would leave the Mac.
WORDS=()
load_words() {
  local file="${KESSIK_PERSONAL_WORDS:-$ROOT/Config/personal-words.txt}" line
  if [[ ! -f "$file" ]]; then
    printf '    no personal words file (%s); generic patterns only\n' "$file"
    return 0
  fi
  if [[ -z "${KESSIK_PERSONAL_WORDS:-}" ]] && git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 \
     && ! git -C "$ROOT" check-ignore -q "$file"; then
    printf 'check-public: %s is not git-ignored. Add "Config/personal-words.txt" to .gitignore first.\n' "$file" >&2
    exit 2
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    [[ -n "$line" ]] && WORDS+=("$line")
  done < <(sort -fu "$file")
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

# Scans text lines on stdin, labelled $1. Each line is "file:line:text" or plain text.
scan_lines() {
  local label="$1" text pattern match word
  local all
  all="$(cat)"
  [[ -n "$all" ]] || return 0
  for pattern in "${GENERIC[@]}"; do
    while IFS= read -r text; do
      [[ -n "$text" ]] || continue
      while IFS= read -r match; do
        [[ -n "$match" ]] || continue
        if [[ "$pattern" == '/Users/'* && "$match" =~ $ALLOWED_USERS ]]; then continue; fi
        if [[ "$label" == app ]] && known_third_party "$match"; then continue; fi
        # The pattern takes only the label before .ts.net, the tailnet's own name.
        if [[ "$pattern" == *'ts\.net' && "$match" =~ $ALLOWED_TAILNETS ]]; then continue; fi
        report "$label: '$match' in: ${text:0:160}"
      done < <(printf '%s\n' "$text" | grep -oE "$pattern" || true)
    done < <(printf '%s\n' "$all" | grep -E "$pattern" || true)
  done
  if (( ${#WORDS[@]} )); then
    for word in "${WORDS[@]}"; do
      while IFS= read -r text; do
        [[ -n "$text" ]] && report "$label: personal word '$word' in: ${text:0:160}"
      done < <(printf '%s\n' "$all" | grep -iwF -- "$word" || true)
    done
  fi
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

# Prints "file: string" for every string in the app bundle.
app_strings() {
  local app="$1" file rel
  # Frameworks/ holds third-party code (Lottie), built elsewhere; its strings are not Kessik's.
  # Fonts and raster images are skipped: their bytes make chance words (a font held "ZACh").
  while IFS= read -r file; do
    rel="${file#"$app"/}"
    strings -a -n 6 "$file" 2>/dev/null | sed "s|^|$rel: |" || true
  done < <(find "$app" -path "$app/Frameworks" -prune -o -type f \
             ! -iname '*.ttf' ! -iname '*.otf' ! -iname '*.png' ! -iname '*.jpg' ! -iname '*.jpeg' -print)
}

# Each scan reads its input by redirection, not from a pipe: a pipe runs scan_lines in a subshell,
# and the hit count would be lost.
scan_app() {
  local app="$1" sym found
  [[ -d "$app" ]] || { printf 'check-public: no app at %s\n' "$app" >&2; exit 2; }
  printf '==> Scanning the built app %s\n' "$app"
  scan_lines "app" < <(app_strings "$app")
  for sym in "${HOME_SYMBOLS[@]}"; do
    found="$(find "$app" -path "$app/Frameworks" -prune -o -type f -print0 \
      | xargs -0 grep -laF -- "$sym" 2>/dev/null | head -1 || true)"
    [[ -n "$found" ]] && report "app: Kessik Home code '$sym' in ${found#"$app"/}"
  done
  return 0
}

run_check() {
  printf '==> Loading the deny list\n'
  load_words
  printf '==> Scanning the public sources\n'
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

# Copies the public sources to a temporary tree, plants a personal string, and runs the check on
# the copy twice: it must fail with the plant and pass without it.
self_test() {
  local words rc
  SELFTEST_DIR="$(mktemp -d)"
  trap 'rm -rf "$SELFTEST_DIR"' EXIT
  local tmp="$SELFTEST_DIR"
  mkdir -p "$tmp/Kessik/App" "$tmp/Kessik/Features/Assistant" "$tmp/Remote/Sources/RemoteWire"
  printf 'let name = "Kessik"\n' > "$tmp/Kessik/App/Clean.swift"
  # Kessik Home only code may hold anything; the check must not read it.
  printf 'let path = "/Users/Shared/home-agent"\n' > "$tmp/Kessik/Features/Assistant/Home.swift"
  printf 'enum Wire {}\n' > "$tmp/Remote/Sources/RemoteWire/Wire.swift"
  printf '{"versions":[]}\n' > "$tmp/release-notes.json"
  words="$tmp/words.txt"
  printf '# synthetic\nplantedperson\n' > "$words"

  printf '==> Self test: a clean copy must pass\n'
  if ! KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$words" "$0" >/dev/null; then
    printf 'check-public: SELF TEST FAILED, the clean copy did not pass.\n' >&2; return 1
  fi
  local plant
  for plant in 'let who = "PlantedPerson"' 'let host = "box.tail1234.ts.net"' \
               'let dir = "/Users/somebody/Developer"' 'let spool = "job-event"'; do
    printf '%s\n' "$plant" > "$tmp/Kessik/App/Planted.swift"
    set +e
    KESSIK_ROOT="$tmp" KESSIK_PERSONAL_WORDS="$words" "$0" >/dev/null 2>&1
    rc=$?
    set -e
    if (( rc != 1 )); then
      printf 'check-public: SELF TEST FAILED, exit %d on the plant %s\n' "$rc" "$plant" >&2; return 1
    fi
    printf '    fails as it must on: %s\n' "$plant"
  done
  rm -f "$tmp/Kessik/App/Planted.swift"
  printf 'check-public: self test passed.\n'
}

if (( SELFTEST )); then self_test; else run_check; fi
