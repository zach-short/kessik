# HANDOFF: Kessik (the ledger)

**What is true.** Read in full, every session. Standing sections are edited in place; the log is
one line per event and is folded after 90 days. Started 2026-12-10.

## Orientation

Kessik is one assistant across Mac, Reach and iPhone. Development comes first.
The person asks once, can correct work from another device and gets a verified
result without operating a terminal. The SSH client and Home edition are part
of the current implementation. Read [AGENTS.md](AGENTS.md), the approved
[vision](docs/product/VISION.md) and the relevant [roadmap](docs/product/ROADMAP.md)
section before the board and the assigned item. Check [the assessment](docs/product/ARCHITECTURE.md)
for branch-specific evidence. Keep the original safety and experiment rules.
The older design below remains historical guidance where compatible. The owner
retains decisions that need a password, an Apple account or a signature.

## Environment

| Fact | Value | Source |
|---|---|---|
| Project | `xcodegen generate` | design section 10 (not run by the board writer) |
| Test | `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` | design section 10 (not run by the board writer) |
| Image conversion | The simulator uses a BMP input to test conversion to JPEG. A failure requires review. | KessikTests/PasteAndUploadTests.swift |
| Site build | `cd site && npm run build` | `site/package.json` |
| Screen walk | `UITests/walk.sh` writes a picture of each named state to `build/walk/`, with top and bottom crops. It does not take a `wk` slot itself, so check `wk slots` first | run 2026-12-12: 32 states, about 6 minutes with a warm cache |

**What an agent cannot verify here.** The physical iPhone, Face ID, App Store Connect and the
Apple developer portal. A session that needs one ends with exactly what Zach should tap and what
should appear, then waits.

## Settled

### 2026-12-16 Product decisions

The [requirements](docs/product/REQUIREMENTS.md) and [experience standards](docs/product/EXPERIENCE.md)
govern new product work. K001 to K142 are product decisions. The board tracks
implementation separately. Reuse recommendations need proof before adoption.
The planning assignment grants no permission to resume building.

### 2026-12-10: the calm workflow design

`docs/design/calm-workflow-2026-12-10.md` is the approved design for the job loop, the calm
pages, onboarding and the two editions. `docs/design/fable-review-2026-12-10.md` wins over
`docs/design/overnight-brief-2026-12-10.md` where they disagree. Auto-answers, auto-starts,
credential paths and App Store uploads ship off.

### 2026-12-14 Optional locks and task controls

Settings > Security has separate switches for app entry and About me. Both default to off.
Keep saved choices. Each change requires authentication. Key and approval checks remain in effect.

Home opens the sidebar over a fixed page. Sessions opens from the menu and has an optional
shortcut. Chat offers the tasks from the most recent request when the owner asks to close one.
Only a tap on a specific action can decline, archive or stop work. Read the current state again
before making that change.

### 2026-12-15 Home suggestions and approval rules

Home shows one live task and up to three other projects. Never turn old chat text into
a suggestion. Check for a waiting question, a due note, work in progress, a recent failure
or an open project item. Show the reason. A pin breaks ties and keeps an otherwise empty
project available. A board item opens a draft. It cannot start work. Read known projects
in groups of 60 and take the first eligible entry in TODO.md or PASSOFF.md per project.

Settings > Task approvals has defaults per Mac and login, with overrides per project
path. Starts require approval by default. The only optional shortcut is an explicit
README test in the main chat. It requires the matching server recipe, the original
request and a check of the file. Keep the question visible if evidence is missing.
Only a verified result can skip review. A worker that stops can still need input.

### 2026-12-15 Questions about a task

Open an agent task and choose "Ask about this task". In main Chat, a question such
as "Does task 42 need me?" opens the conversation for the matching task. A reply to
the worker still needs the separate controls on the task page.

Home requires the mini's `task-ask` command for these questions. The mini keeps the
last 20 exchanges for each task. A retry uses the same request ID. The phone shows
the worker message separately and keeps it out of the request. If the mini lacks
the command, show the update notice. Never send the question as a worker instruction.

The mini can describe the assignment and recent events. A session end cannot prove
that a change passed its checks. The next phone test must connect a specific question,
one reply and an independently verified result across a disconnect. Check that the
owner can finish the task without opening the terminal.

### 2026-12-15 Quiet chat

Read the [component rules](docs/design/design-system.md) before changing a screen.
Quiet is the chosen conversation design. Keep native editing, system permissions
and task authorization intact. Home, Chat and Tasks use the same three buttons.
Settings > Tabs moves them to the bottom. Settings > Landscape and the full-screen
Edit button use the same scene editor. Settings > Design gallery uses sample data
in Home debug builds only.

### 2026-12-15 Mac window search

The Mac preview reads one window snapshot on request. Search and copy run on the
Mac without chat calls. Ask mini can send the reviewed text over SSH for a
suggested line. The 60-second test directs clicks only to its own grid.
Search cannot operate the source window. See
[Mac checks and benchmark](Mac/README.md) for the network restriction in tests
and the timing boundaries. The task workspace still uses sample data.

## Code map

- `Kessik/`: the app (App, Components, Features, Models, SSH, Theme).
- `KessikTests/`: unit tests.
- `Remote/`: Kessik Remote, the Mac input helper.
- `Mac/`: the native desktop preview and local window search.
- `site/`: the Astro site.
- `scripts/`: the `kessik` CLI, `archive.sh`, `store-shots.sh`.
- `docs/design/`: designs and reviews.

## Invariants

- Real job tests run only in `~/Developer/sandbox/kessik-test` with the `haiku` model.
- No session runs `sudo`; a step that needs the password is listed for Zach.

## Known facts and quirks

## Log

One line per event, unnumbered, oldest first, each ending in a pointer. Closing an item writes
`- <date> · closed item <n>`, citing the item by its number only.

- 2026-12-10 · board opened from docs/design/calm-workflow-2026-12-10.md
- 2026-12-12 · board: held items 26, 28, 29, 87, 148, 150 to 153 and 155 to 160 by the owner's decision · PASSOFF.md

## Style rules

Swift follows the existing code in `Kessik/`. Documents follow `~/.claude/reference/writing-style.md`.
- 2026-12-10 · closed item 4
- 2026-12-10 · closed item 27
- 2026-12-10 · closed item 3
- 2026-12-10 · closed item 14
- 2026-12-10 · closed item 15
- 2026-12-10 · closed item 20
- 2026-12-10 · closed item 17
- 2026-12-10 · closed item 16
- 2026-12-10 · closed item 22
- 2026-12-10 · closed item 24
- 2026-12-10 · closed item 25
- 2026-12-10 · closed item 11
- 2026-12-10 · autopilot run ended; report in docs/design/overnight-report-2026-12-10.md
- 2026-12-10 · closed item 59
- 2026-12-10 · closed item 61
- 2026-12-10 · closed item 74
- 2026-12-10 · closed item 60
- 2026-12-10 · closed item 71
- 2026-12-10 · closed item 62
- 2026-12-10 · closed item 75
- 2026-12-10 · closed item 77
- 2026-12-10 · closed item 80
- 2026-12-10 · closed item 81 (owner answered in chat; answers in its item file)
- 2026-12-10 · closed item 83
- 2026-12-10 · closed item 85
- 2026-12-10 · closed item 76
- 2026-12-10 · closed item 91
- 2026-12-10 · closed item 78
- 2026-12-10 · closed item 88
- 2026-12-10 · closed item 82
- 2026-12-10 · closed item 92
- 2026-12-10 · closed item 89
- 2026-12-10 · closed item 98
- 2026-12-10 · closed item 84
- 2026-12-10 · closed item 100
- 2026-12-10 · closed item 56
- 2026-12-10 · closed item 103 (scope)
- 2026-12-10 · closed item 95
- 2026-12-10 · closed item 101
- 2026-12-10 · closed item 104
- 2026-12-10 · closed item 109 (scope)
- 2026-12-10 · closed item 96
- 2026-12-10 · closed item 102
- 2026-12-10 · closed item 110
- 2026-12-10 · closed item 111
- 2026-12-10 · closed item 112
- 2026-12-10 · closed item 121
- 2026-12-10 · closed item 58
- 2026-12-10 · closed item 105
- 2026-12-10 · closed item 125
- 2026-12-11 · closed item 122
- 2026-12-11 · closed item 126
- 2026-12-11 · closed item 131
- 2026-12-11 · closed item 130
- 2026-12-11 · closed item 132
- 2026-12-11 · closed item 127
- 2026-12-11 · closed item 124
- 2026-12-11 · closed item 106
- 2026-12-11 · closed item 133
- 2026-12-11 · closed item 123
- 2026-12-11 · closed item 135
- 2026-12-12 · closed item 144 (P5 with the owner still owed)
- 2026-12-15 · closed item 164
- 2026-12-15 · closed item 162
- 2026-12-15 · closed item 163
- 2026-12-15 · closed item 167
- 2026-12-15 · closed item 161
- 2026-12-15 · closed item 181
- 2026-12-15 · closed item 168
- 2026-12-15 · closed item 166
- 2026-12-15 · closed item 172
- 2026-12-15 · closed item 177
- 2026-12-15 · closed item 171
- 2026-12-15 · closed item 173
- 2026-12-15 · closed item 176
- 2026-12-15 · closed item 178
- 2026-12-15 · autopilot run · docs/incomplete/autopilot-2026-12-15/RUNDOWN.md
- 2026-12-15 · closed item 169
- 2026-12-15 · closed item 174
- 2026-12-15 · closed item 179
- 2026-12-15 · closed item 186
- 2026-12-15 · closed item 183
- 2026-12-15 · closed item 188
- 2026-12-16 · closed item 185
- 2026-12-16 · closed item 182
- 2026-12-16 · closed item 184
- 2026-12-16 · closed item 187
- 2026-12-16 · closed item 189
- 2026-12-16 · closed item 140
- 2026-12-16 · closed item 190
- 2026-12-16 · closed item 141
- 2026-12-16 · closed item 128
- 2026-12-16 · closed item 108
- 2026-12-16 · closed item 129
- 2026-12-16 · closed item 192
- 2026-12-16 · closed item 191
- 2026-12-16 · closed item 149
- 2026-12-16 · closed item 193
- 2026-12-16 · closed item 194
- 2026-12-16 · closed item 195
- 2026-12-16 · autopilot run closed; rundown docs/incomplete/autopilot-2026-12-16/RUNDOWN.md
- 2026-12-16 · owner approved the product direction across ten rounds. See docs/product/VISION.md and docs/product/ARCHITECTURE.md.
