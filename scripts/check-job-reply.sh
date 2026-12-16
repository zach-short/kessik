#!/usr/bin/env bash
#
# check-job-reply.sh: runs the Mac-side job reply script (item 113) on fixed screens and fake panes.
#
#   scripts/check-job-reply.sh                 the full gate
#   scripts/check-job-reply.sh --script PATH   run the classify and send checks on another copy of
#                                              the script (a mutant), without the source check
#
# 1. Source: scripts/job-reply/generate.pl builds the script from JobReply.swift and Tmux.swift,
#    as the app does, and it must equal scripts/job-reply/job-reply.pl. JobReplyTests checks that
#    the file equals `JobReply.script`, so this gate runs the text that the app sends.
# 2. Classify: every fixture screen must read the state that its expected list names. The saved
#    screens are real Claude Code 2.1.346, 2.1.345 and 2.1.341 screens from proof P11: each one with a
#    dialog on it must read `unknown`, and the idle 2.1.345 and 2.1.346 screens `idle-empty`. The
#    crafted screens are the 42 of the item 113 Deep review and two of its second review.
# 3. Send: each folder in scripts/job-reply/scenarios plays one pane through a fake tmux and a
#    fake lsof. The script's last line must start with the scenario's expected words, and the keys
#    it sent must be exactly the expected keys. Each run loads scripts/job-reply/fake/WallJump.pm,
#    which steps the wall clock back an hour after its first reading, so a deadline timed with the
#    wall clock fails the pause scenarios, or runs past the 10 second limit of each run; only the
#    monotonic clock passes.
# 4. Key tables: each scripts/job-reply/tables/V.txt is the P11 key table of a listed or checked
#    version. p11-table.pl must read the same table from the saved screens of that version (a cell
#    marked "recorded" has no saved after screen and must read "missing"), so the table that
#    p11.sh compares a new version with is the one its screens show (item 140).
#
# It exits 0 when every check passes, 1 when one fails, 2 on a usage or setup error.
set -u

here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
dir="$here/job-reply"
script="$dir/job-reply.pl"
source_check=1
if [ "${1:-}" = "--script" ]; then
  [ -n "${2:-}" ] && [ -f "$2" ] || { echo "usage: check-job-reply.sh [--script PATH]" >&2; exit 2; }
  script=$2
  source_check=0
elif [ -n "${1:-}" ]; then
  echo "usage: check-job-reply.sh [--script PATH]" >&2
  exit 2
fi
perl=/usr/bin/perl
[ -x "$perl" ] || { echo "no $perl" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/check-job-reply.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
fail=0

if [ $source_check = 1 ]; then
  if ! "$perl" "$dir/generate.pl" "$root" > "$work/generated.pl"; then
    echo "FAIL source: generate.pl could not build the script"
    fail=1
  elif ! cmp -s "$work/generated.pl" "$script"; then
    echo "FAIL source: scripts/job-reply/job-reply.pl is not the script that JobReply.swift builds"
    diff "$work/generated.pl" "$script" | head -20
    fail=1
  else
    echo "ok   source: job-reply.pl is the script that JobReply.swift builds"
  fi
fi
"$perl" -c "$script" > /dev/null 2>&1 || { echo "FAIL the script does not compile"; exit 1; }

# 2. Classify.
screens=0
bad=0
for list in "$dir"/fixtures/*-expected.txt; do
  while read -r want file; do
    [ -n "$want" ] || continue
    got=$("$perl" "$script" classify < "$dir/fixtures/$file" | head -1)
    got=${got#* }
    screens=$((screens + 1))
    if [ "$got" != "$want" ]; then
      echo "FAIL classify: $file reads $got, not $want"
      bad=$((bad + 1))
    fi
  done < "$list"
done
if [ $bad = 0 ]; then
  echo "ok   classify: $screens screens read their expected state"
else
  fail=1
fi

# 3. Send.
sed -e "s|^my \$TMUX = 'tmux';\$|my \$TMUX = '$dir/fake/tmux';|" \
    -e "s|^my \$LSOF = '/usr/sbin/lsof';\$|my \$LSOF = '$dir/fake/lsof';|" "$script" > "$work/fake.pl"
if ! grep -q "^my \$TMUX = '$dir/fake/tmux';\$" "$work/fake.pl" || ! grep -q "^my \$LSOF = '$dir/fake/lsof';\$" "$work/fake.pl"; then
  echo "FAIL send: the script has no \$TMUX or \$LSOF line to point at the fakes"
  exit 1
fi
runs=0
bad=0
for s in "$dir"/scenarios/*/; do
  s=${s%/}
  name=$(basename "$s")
  state="$work/state-$name"
  mkdir "$state"
  echo start > "$state/phase"
  : > "$state/keys"
  b64=$(base64 < "$s/text" | tr -d '\n')
  read -r pa pb < "$s/pauses"
  # alarm lasts across exec, so a run that never ends (a deadline loop on a wall clock that went
  # back) is killed after 10 seconds and prints no result, which fails.
  line=$(FAKE_SCENARIO="$s" FAKE_STATE="$state" "$perl" -e 'alarm 10; exec @ARGV or exit 127' \
    "$perl" -I"$dir/fake" -MWallJump "$work/fake.pl" send "job-9" "$b64" "$pa" "$pb" | grep '^__KESSIK_REPLY__ ' | tail -1)
  line=${line#__KESSIK_REPLY__ }
  want=$(cat "$s/expect")
  runs=$((runs + 1))
  case "$line" in
    "$want"|"$want "*) ;;
    *) echo "FAIL send $name: the script said \"$line\", not \"$want\""; bad=$((bad + 1)); continue ;;
  esac
  if ! cmp -s "$state/keys" "$s/keys"; then
    echo "FAIL send $name: the keys were not the expected keys"
    diff "$s/keys" "$state/keys" | sed 's/^/     /'
    bad=$((bad + 1))
  fi
done
if [ $bad = 0 ]; then
  echo "ok   send: $runs scenarios gave their expected result and keys"
else
  fail=1
fi

# 4. Key tables.
tables=0
bad=0
for table in "$dir"/tables/*.txt; do
  [ -f "$table" ] || continue
  v=$(basename "$table" .txt)
  case "$v" in 2.1.*) tag="v${v##*.}" ;; *) tag="v$(echo "$v" | tr . -)" ;; esac
  want=$(grep -v "^#" "$table" | awk "NF { print \$1, \$2, (\$4 == \"recorded\" ? \"missing\" : \$3) }")
  got=$("$perl" "$dir/p11-table.pl" "$dir/fixtures/saved" "$tag")
  tables=$((tables + 1))
  if [ "$got" != "$want" ] || [ "$(echo "$want" | wc -l | tr -d " ")" != 22 ]; then
    echo "FAIL tables: the saved $tag screens do not give the key table in tables/$v.txt"
    diff <(echo "$want") <(echo "$got") | sed "s/^/     /"
    bad=$((bad + 1))
  fi
done
if [ $bad = 0 ]; then
  echo "ok   tables: $tables key tables read the same from their saved screens"
else
  fail=1
fi

if [ $fail = 0 ]; then echo "check-job-reply: pass"; else echo "check-job-reply: FAIL"; fi
exit $fail
