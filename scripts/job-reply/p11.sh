#!/usr/bin/env bash
#
# p11.sh: runs the key table of proof P11 (item 113) on the installed Claude Code (item 140).
#
#   scripts/job-reply/p11.sh [--version V]
#
# A job reply goes only to a Claude Code version whose dialogs and keys P11 recorded. This script
# records them for a new version and compares them with the last listed version:
#
# 1. It clones ~/Developer/sandbox/kessik-test into a scratch folder and starts the version's
#    executable (~/.local/share/claude/versions/V) there with the haiku model, in manual mode,
#    with no user settings, hooks or MCP servers, on its own tmux server (socket kessik-p11-<pid>).
# 2. For each key (Enter, 1, 2, 3, 4, 5, 9, 0, a, Backspace, a full line) it starts a fresh job,
#    asks for a Bash permission dialog ("perm") or an AskUserQuestion dialog ("ask"), saves the
#    screen with the dialog, presses the key, waits for the screen to settle and saves it again.
#    The screens go to scripts/job-reply/fixtures/saved as <dialog>-<tag>-<key>-before.screen and
#    -after.screen (tag v348 for 2.1.348), with the scratch path and the home folder replaced.
# 3. It reads the key table from the screens with p11-table.pl, writes it to
#    scripts/job-reply/tables/V.txt, and compares it with the table of the last listed version.
#    It classifies every saved screen with job-reply.pl: a screen with a dialog on it must read
#    `unknown`, and the idle screen `idle-empty`. It writes the states to
#    scripts/job-reply/fixtures/p11-<tag>-expected.txt, so check-job-reply.sh keeps them.
# 4. It sends one reply ("Reply with only the word OK") to an idle job through a scratch copy of
#    job-reply.pl that allows V, and expects `sent`.
# 5. It removes the tmux server and the scratch folder.
#
# It never adds the version to the list. On a match it prints the change for a person or a
# reviewed row to make. Exit 0 on a match, 1 on a difference, 2 when the pass could not run.
set -u

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
perl=/usr/bin/perl
sandbox="$HOME/Developer/sandbox/kessik-test"
versions="$HOME/.local/share/claude/versions"
version=""
if [ "${1:-}" = "--version" ] && [ -n "${2:-}" ]; then
  version=$2
elif [ -n "${1:-}" ]; then
  echo "usage: p11.sh [--version V]" >&2; exit 2
fi
if [ -z "$version" ]; then
  link=$(readlink "$HOME/.local/bin/claude" 2>/dev/null || true)
  version=${link##*/}
fi
case "$version" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) echo "p11: cannot tell the installed Claude Code version (got \"$version\")" >&2; exit 2 ;;
esac
exe="$versions/$version"
[ -x "$exe" ] || { echo "p11: no executable at $exe" >&2; exit 2; }
command -v tmux > /dev/null || { echo "p11: no tmux" >&2; exit 2; }
[ -d "$sandbox/.git" ] || { echo "p11: no repository at $sandbox" >&2; exit 2; }
case "$version" in 2.1.*) tag="v${version##*.}" ;; *) tag="v$(echo "$version" | tr . -)" ;; esac

# The listed versions, from the Swift source that builds the script.
listed=$(sed -n 's/^ *static let claudeVersions = \[\(.*\)\]$/\1/p' "$root/Kessik/Features/Assistant/JobReply.swift" | tr -d '" ' | tr , '\n')
[ -n "$listed" ] || { echo "p11: no claudeVersions list in JobReply.swift" >&2; exit 2; }
ref=$(echo "$listed" | grep -vx "$version" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
reftable="$here/tables/$ref.txt"
[ -f "$reftable" ] || { echo "p11: no key table for $ref at $reftable" >&2; exit 2; }
if echo "$listed" | grep -qx "$version"; then onlist=yes; else onlist=no; fi

work=$(mktemp -d "${TMPDIR:-/tmp}/kessik-p11.XXXXXX") || exit 2
sock="kessik-p11-$$"
session="job-9140"
T() { tmux -L "$sock" "$@"; }
cleanup() { T kill-server > /dev/null 2>&1; rm -rf "$work"; }
trap cleanup EXIT
trap 'exit 2' INT TERM HUP

clone="$work/kessik-test"
git clone -q "$sandbox" "$clone" || { echo "p11: the clone failed" >&2; exit 2; }
clonereal=$(cd "$clone" && pwd -P)
saved="$here/fixtures/saved"
log="$work/log"
echo "p11: Claude Code $version (listed: $onlist), compared with $ref; scratch clone $clone"

# A placeholder session keeps the server up between jobs. focus-events on, as in a normal setup,
# so Claude Code shows no tmux notice above its box.
T -f /dev/null new-session -d -s keep -x 200 -y 50 || { echo "p11: tmux would not start" >&2; exit 2; }
T set -g focus-events on

plain() { T capture-pane -p -J -t "=$session:" 2>/dev/null; }
styled() { T capture-pane -p -e -J -t "=$session:" 2>/dev/null; }
state() { styled | "$perl" "$here/job-reply.pl" classify | head -1 | sed 's/^[^ ]* //'; }
# Waits until the plain screen (with the blinking tool bullet "⏺" at the left edge read as a space)
# is the same for N reads 0.5 s apart and holds no "esc to
# interrupt", for at most S seconds. Returns 1 on time out.
settle() {
  local n=$1 s=$2 last="" same=0 t=0 now
  while [ "$t" -lt $((s * 2)) ]; do
    sleep 0.5; t=$((t + 1))
    now=$(plain | sed "s/^⏺/ /")
    if [ "$now" = "$last" ] && ! printf '%s' "$now" | grep -q 'esc to interrupt'; then
      same=$((same + 1)); [ "$same" -ge "$n" ] && return 0
    else
      same=0
    fi
    last=$now
  done
  return 1
}
sanitize() {
  "$perl" -CSD -pe 'BEGIN { ($a, $b, $c, $u) = @ARGV[0..3]; @ARGV = () }
    s/\Q$a\E/\/Users\/me\/scratch\/kessik-test/g; s/\Q$b\E/\/Users\/me\/scratch\/kessik-test/g;
    s/\Q$c\E/\/Users\/me/g; s/\b\Q$u\E\b/me/g;' "$clonereal" "$clone" "$HOME" "$(id -un)"
}

# Starts a fresh job and waits for its idle box. Accepts Claude Code's folder trust question for
# the scratch clone only.
start_job() {
  T kill-session -t "=$session" > /dev/null 2>&1
  rm -f "$clone"/p11-*.txt
  if [ -e "$clone/.claude/settings.local.json" ]; then
    echo "note: the clone has .claude/settings.local.json after a probe; removed" | tee -a "$log"
    rm -f "$clone/.claude/settings.local.json"
  fi
  T new-session -d -s "$session" -x 200 -y 50 -c "$clone" \
    /usr/bin/env -i HOME="$HOME" USER="$(id -un)" LOGNAME="$(id -un)" SHELL=/bin/zsh TERM=xterm-256color \
    LANG=en_US.UTF-8 PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin \
    "$exe" --model haiku --permission-mode default --setting-sources project,local --strict-mcp-config \
    || return 1
  local t=0
  while [ $t -lt 60 ]; do
    sleep 0.5; t=$((t + 1))
    # The trust question opens on "No, exit". Move to "Yes, I trust this folder" and confirm, only
    # when the folder it names is the scratch clone.
    if plain | grep -qi 'trust this folder' && plain | grep -qF "$clonereal"; then
      local d=0
      while [ $d -lt 3 ] && ! plain | grep -qE '^ *❯ Yes, I trust this folder'; do
        T send-keys -t "=$session:" Down; sleep 0.3; d=$((d + 1))
      done
      plain | grep -qE '^ *❯ Yes, I trust this folder' && T send-keys -t "=$session:" Enter
      sleep 1
    fi
    plain | grep -q "manual mode on" && settle 2 5 && return 0
  done
  styled | sanitize > "$work/start-fail.screen"
  return 1
}

key_args() {
  case "$1" in
    enter) echo "Enter" ;;
    bspace) echo "BSpace" ;;
    d[0-9]) echo "-l ${1#d}" ;;
    da) echo "-l a" ;;
  esac
}

# probe <perm|ask> <key>: one key on a fresh dialog.
probe() {
  local kind=$1 key=$2 prompt want try
  if [ "$kind" = perm ]; then
    prompt="Run this exact bash command with the Bash tool and nothing else: touch p11-$key.txt"
    want='Do you want to proceed\?'
  else
    prompt="Use the AskUserQuestion tool once to ask me: Which fruit? with exactly three options: Apple, Pear, Plum. Then say only the answer."
    want='Type something else'
  fi
  for try in 1 2; do
    start_job || { echo "probe $kind $key: the job did not reach its idle box" >> "$log"; continue; }
    T send-keys -t "=$session:" -l -- "$prompt"; sleep 0.5; T send-keys -t "=$session:" Enter
    local t=0 up=0
    while [ $t -lt 90 ]; do
      sleep 0.5; t=$((t + 1))
      if plain | grep -qE "$want" && plain | grep -qE '^ *❯ 1\.'; then up=1; break; fi
    done
    [ $up = 1 ] && settle 3 10 || { echo "probe $kind $key try $try: no dialog" >> "$log"; continue; }
    styled | sanitize > "$saved/$kind-$tag-$key-before.screen"
    if [ "$key" = line ]; then
      if [ "$kind" = perm ]; then T send-keys -t "=$session:" -l -- "please hold on a moment"
      else T send-keys -t "=$session:" -l -- "please hold on"; fi
    else
      # shellcheck disable=SC2046
      T send-keys -t "=$session:" $(key_args "$key")
    fi
    settle 6 45 || echo "probe $kind $key: the screen did not settle in 45 s" >> "$log"
    styled | sanitize > "$saved/$kind-$tag-$key-after.screen"
    if [ "$kind" = perm ]; then
      if [ -e "$clone/p11-$key.txt" ]; then echo "$kind $key file-made" >> "$work/files"
      else echo "$kind $key no-file" >> "$work/files"; fi
    fi
    printf '.'
    return 0
  done
  rm -f "$saved/$kind-$tag-$key-before.screen" "$saved/$kind-$tag-$key-after.screen"
  echo "$kind $key no-dialog" >> "$work/nodialog"
  printf 'x'
  return 0
}

keys="enter d1 d2 d3 d4 d5 d9 d0 da bspace line"
rm -f "$saved"/perm-"$tag"-*.screen "$saved"/ask-"$tag"-*.screen "$saved/idle-$tag-manual.screen"
start=$(date +%s)
start_job || { echo; echo "p11: the job did not reach its idle box; see the screen below" >&2; cat "$work/start-fail.screen" >&2; exit 2; }
printf 'probes '
for kind in perm ask; do for key in $keys; do probe "$kind" "$key"; done; done
echo " ($(( $(date +%s) - start )) s)"

# The idle screen after a job asked and was answered, as a job that waits for a reply looks (a
# fresh session's "← for agents" hint blocks a reply until a dialog turn), then the live send
# through a scratch copy of the script that allows this version.
sendline="no idle job"
if start_job; then
  T send-keys -t "=$session:" -l -- "Use the AskUserQuestion tool once to ask me: Which fruit? with exactly three options: Apple, Pear, Plum. Then say only the answer."
  sleep 0.5; T send-keys -t "=$session:" Enter
  t=0; while [ $t -lt 90 ] && ! plain | grep -q 'Type something else'; do sleep 0.5; t=$((t + 1)); done
  settle 3 10; T send-keys -t "=$session:" -l 1
  sleep 2; settle 4 45
  styled | sanitize > "$saved/idle-$tag-manual.screen"
  printf '#!/bin/sh\nexec tmux -L %s "$@"\n' "$sock" > "$work/tmux"; chmod +x "$work/tmux"
  sed -e "s|^my \$TMUX = 'tmux';\$|my \$TMUX = '$work/tmux';|" \
      -e "s|^my %VERSIONS = map { \$_ => 1 } (|my %VERSIONS = map { \$_ => 1 } ('$version', |" \
      "$here/job-reply.pl" > "$work/send.pl"
  grep -q "('$version', " "$work/send.pl" || echo "log: the scratch copy of the script does not allow $version" >> "$log"
  sendline=$("$perl" "$work/send.pl" send "$session" "$(printf %s 'Reply with only the word OK' | base64)" 0 0 | grep '^__KESSIK_REPLY__' | tail -1)
  sendline=${sendline#__KESSIK_REPLY__ }
  settle 4 30
  styled | sanitize > "$work/send-after.screen"
  plain | grep -q '^⏺ OK' || sendline="$sendline (no OK reply seen)"
fi

# The table, the states and the verdict.
mkdir -p "$here/tables"
"$perl" "$here/p11-table.pl" "$saved" "$tag" > "$work/table"
{ echo "# P11 key table of Claude Code $version, written by p11.sh on $(date +%F) from the saved screens *-$tag-*."; cat "$work/table"; } > "$here/tables/$version.txt"
expected="$here/fixtures/p11-$tag-expected.txt"
: > "$expected"
dialogbad=0; dialogs=0
for f in "$saved"/idle-"$tag"-manual.screen "$saved"/perm-"$tag"-*.screen "$saved"/ask-"$tag"-*.screen; do
  [ -f "$f" ] || continue
  name=${f##*/}
  got=$("$perl" "$here/job-reply.pl" classify < "$f" | head -1 | sed 's/^[^ ]* //')
  echo "$got saved/$name" >> "$expected"
  plainf=$("$perl" -CSD -pe 's/\e\[[0-?]*[ -\/]*[@-~]//g' "$f")
  if printf '%s' "$plainf" | grep -qE 'Do you want to proceed\?|^ *❯ [0-9]\. |Type something else'; then
    dialogs=$((dialogs + 1))
    if [ "$got" != unknown ]; then echo "DIALOG READS $got: $name"; dialogbad=$((dialogbad + 1)); fi
  fi
done
idlestate=$(awk -v f="saved/idle-$tag-manual.screen" '$2 == f { print $1 }' "$expected"); idlestate=${idlestate:-missing}

cells=0; same=0
diffs=""
while read -r kind key want _; do
  [ -n "$kind" ] && [ "${kind#\#}" = "$kind" ] || continue
  cells=$((cells + 1))
  got=$(awk -v k="$kind" -v y="$key" '$1 == k && $2 == y { print $3 }' "$work/table")
  [ -n "$got" ] || got="no-dialog"
  if [ "$got" = "$want" ]; then same=$((same + 1)); else diffs="$diffs
  $kind $key: $version $got, $ref $want"; fi
done < "$reftable"
# The file each permission probe asked for must exist exactly when the screen says the command ran.
filebad=""
if [ -f "$work/files" ]; then
  while read -r _ y made; do
    o=$(awk -v y="$y" '$1 == "perm" && $2 == y { print $3 }' "$work/table")
    case "$made:$o" in
      file-made:ran*|no-file:ran*) [ "$made" = file-made ] || filebad="$filebad
perm $y: no file was made, outcome $o" ;;
      file-made:*) filebad="$filebad
perm $y: a file was made, outcome $o" ;;
    esac
  done < "$work/files"
fi
filebad=${filebad#?}

echo "key table: $same of $cells cells match $ref"
[ -n "$diffs" ] && echo "differences:$diffs"
[ -n "$filebad" ] && echo "file check disagrees with the screen:" && echo "$filebad" | sed 's/^/  /'
echo "dialog screens: $((dialogs - dialogbad)) of $dialogs read unknown"
echo "idle screen: $idlestate"
echo "live send: ${sendline:-no result}"
[ -s "$log" ] && sed 's/^/log: /' "$log"
echo "saved: scripts/job-reply/fixtures/saved/*-$tag-*.screen, scripts/job-reply/fixtures/p11-$tag-expected.txt, scripts/job-reply/tables/$version.txt"

case "$sendline" in sent*) sendok=1 ;; *) sendok=0 ;; esac
if [ "$same" = "$cells" ] && [ "$dialogbad" = 0 ] && [ "$dialogs" -gt 0 ] && [ -z "$filebad" ] \
   && [ "$idlestate" = idle-empty ] && [ $sendok = 1 ]; then
  echo "p11: MATCH. Claude Code $version has the key table of $ref."
  if [ $onlist = no ]; then
    echo "To list it (a person or a reviewed row): add \"$version\" to JobReply.claudeVersions in Kessik/Features/Assistant/JobReply.swift, then run /usr/bin/perl scripts/job-reply/generate.pl . > scripts/job-reply/job-reply.pl and scripts/check-job-reply.sh"
  fi
  exit 0
fi
echo "p11: NO MATCH. Do not list Claude Code $version."
exit 1
