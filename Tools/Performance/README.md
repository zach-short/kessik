# Kessik performance on a Mac

Run `scripts/kessik performance install` once on the Mac that hosts the workers. The
login service checks local activity every minute while you are signed in. It starts
with new turns. It needs no model call, app window or agent instruction.

Run these commands from the Kessik repository.

| Command | Result |
| --- | --- |
| `scripts/kessik performance` | Last scan, skipped records, model usage, turn times and command results |
| `scripts/kessik performance recent` | Latest requests with linked workers, elapsed time and command exits |
| `scripts/kessik performance jobs` | Phone job events, including jobs without a linked agent |
| `scripts/kessik performance stop` | Remove the login service and keep the private measurements |

Install again to update the saved copy. After a pause, the next scan can read
events that occurred during the pause if the files still exist. The observer
keeps its original start time. It does not change either model configuration.

## What the numbers mean

The observer reads local Claude Code records for both profiles and local Codex
session files. A turn starts with a user event or a Codex task start. Claude
notifications can start additional turns. A single assignment can span several
turns. A silent turn stays open without an observed end. A reply, a worker
handback or a session end cannot establish acceptance.

Claude usage includes input, cache writes, cache reads and output. The observer
counts each message ID once. It uses the largest observed count for streamed
copies. Codex usage comes from individual response records. The observer ignores
cumulative snapshots and Codex approval review sessions. It never infers usage
from text length. These are token counts, not charges against a subscription.

The recent view adds workers only when the runtime supplies a parent reference.
It measures elapsed time to the last linked end, including overlapping work once.
A dash means unknown. A plus indicates missing usage in a known turn. Missing
workers or incomplete logs can leave other totals partial. The model view lists
each worker separately. Do not add those counts to the recent view.

The observer reads job event filenames in the shared Home queue. A retained
working event through an end event gives an observed span. Waiting, an end or
missing history leaves the product result open. A job can link through its
exact tmux session name in Claude or a Kessik archive entry. Conflicting
identities prevent attribution. Job keys in reports are local pseudonyms.

The observer counts exits and queue time in the local wk command log. It associates
a command with a turn only when the observed interval and exact working directory
identify a single closed turn. This is evidence about that command. A zero exit
alone says nothing about which required checks ran. A failure can be a deliberate
test of a defect. Review these results before drawing conclusions.

## Fair comparisons

The observer never ranks unrelated work. Keep reviewed trials in the separate
B6 scorecard. Use a frozen task and independent quality evidence. Compare quality
first, then complete token totals, then elapsed time. Keep an outcome undecided
when required evidence is absent. A worker cannot award itself a pass through
its answer. The observer does not evaluate design taste or change routing.

## Local data

The service runs as the signed-in user. It parses event records locally, including
records that contain conversations. It stores counts, times, status, model, effort,
command class and keyed identifiers in the private file
`~/.local/state/agent-outcomes/performance.sqlite3`. It saves no prompt, reply,
command text or working path. It sends nothing over the network. The account
owner can read and modify the database. This is independent collection with
no protection against deliberate tampering by programs with the same access.
An agent running solely on another machine needs an observer on that machine.

Run `/usr/bin/python3 -B -m unittest discover -s Tools/Performance` for local
tests with synthetic records. These tests need no accounts or live workers.
