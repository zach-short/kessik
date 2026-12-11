# One primary chat thread, with tasks as their own threads: scope for item 125 (2026-12-10)

Scope only. This document builds nothing. The build starts with phase 1 (section 14): row K 126, ready to build, on the phone alone. It answers the five questions of `passoff/125-one-primary-chat-thread-with-tasks-as-their-own.md`, proposes rows for both boards, and names the open rows that change.

The owner's ask, in short: the owner stays in one primary chat. A request starts there. Each task (a started suggestion, a job) gets its own thread in the Tasks tab, and the primary chat keeps only a short line that links to it. There is no new chat for each request. The primary thread never ends; when it gets long, it compacts itself so that the agent keeps working.

Sources: the owner's words in the pass-off, four private reference screenshots described to this session by the board session in its own words (no text from them is copied here), the owner's decisions of 2026-12-10 (all tasks start in auto mode, Kessik items 123 and home-server 217; the agent answers a waiting job in the chat, Kessik item 113 and home-server items 205 to 211 and 216), and the code of both repositories.

Short names: K is this repository, HS is the home-server repository (read only for this scope), "the mini" is the Mac mini that runs the home assistant, "a job" is a hand-off card past approval (a Claude Code session in tmux), "a task" is an item of the owner's task list on the mini (HS item 178).

Fixed for this design (not reopened here):

- Chat text, mail, calendar and facts stay on the mini and go only to local models. A cloud model never reads them. Compaction follows the same rule.
- The taint rules stay as they are: a topic that read mail, calendar, a board item, job output or a shared file loses `remember` and `propose_handoff` for the rest of that topic (HS `agent/assistant/brain.py:6-10`).
- The owner's words reach a job as typed. No model writes or edits them on the way (K item 113, design `answer-jobs-from-chat-2026-12-10.md` section 4).
- A chip, a link, a task line or a voice answer never approves anything. Signed approval buttons stay on cards.
- Kessik draws everything with its own `Theme`. No other product's name, art or text.

## 1. What exists, verified 2026-12-10

K at `7e34451` (this branch, equal to `main`); HS at its working tree. The live assistant database is in the agent user's 0700 folder, so this session could not read it; the counts of existing chats are not verified.

| Claim | Verified state | Citation |
|---|---|---|
| The mini keeps chats as `conversations` with `messages` | Yes; one row per chat, title, times | HS `agent/assistant/store.py:10-15` |
| A chat is split into topics; taint is per topic | Yes; topic ids are never reused | HS `store.py:39-42`, `:274-330` |
| A topic ends after 30 quiet minutes or on New topic | `TOPIC_IDLE = 30 min`; verb `topic-new` | HS `store.py:117`, `:292-311`; `cli.py:161-162` |
| The model's context is the current topic only | Yes, and only its last 24 messages | HS `brain.py:6-10`, `:521-524`; `agent/config.json:33` (`history_messages: 24`) |
| Nothing summarizes or compacts older text today | Grep for `summar` and `compact` in `agent/assistant/` finds only this design's absence: no summary table, no compaction step | HS `store.py` schema `:9-76`; `brain.py:550-602` |
| A send with no chat id makes a new chat | Yes: `conv` null calls `new_conversation` with the first line as title | HS `cli.py:151` |
| A primary chat already exists on the mini | Item 177 made the most recent plain chat "Everything", in place, once; Everything cannot be deleted | HS `store.py:896-910`, `:230-241`, `:186-187` |
| Project channels exist on the mini, one conversation per repo | Yes (HS item 177 DONE); not built on the phone (K item 63 OPEN) | HS `store.py:913-1003`; `PASSOFF.md` row 63 |
| The phone's chat list shows plain chats and Everything | `convs` leaves out project and manual channels | HS `store.py:205-215` |
| The `conv` verb returns every message of a chat | `messages(db, cid, after)` has no limit and no "before" paging | HS `store.py:698-720`; `cli.py:129-132` |
| Job state changes go to Telegram, not to a chat | `pump` moves the card state and calls `notify` only | HS `agent/assistant/jobs.py:115-150` |
| A job belongs to a chat only by `handoffs.conv_id` and `message_id` | Yes; no thread of its own | HS `store.py:22-25`, `:80` |
| Job references and a thread verb are planned | HS item 192 OPEN: `messages.refs` and a `thread` verb | HS `passoff/192-*.md` |
| The job's question reaches the mini | Only after HS item 108 (hooks, OPEN); HS item 216 (IN FLIGHT) reads it from the event when present | HS `PASSOFF` rows 108, 216 |
| The phone can read and answer a plain question from the pane | Planned, K item 113 (OPEN), the one-script checked send | `passoff/113-*.md` |
| The Chat tab root is one chat, with a pen and Recents in the drawer | Yes (K item 110 DONE): `ChatTabState`, `ChatList`, `ChatDrawer` with Recents, Recently deleted, Search and the pen | K `Kessik/Features/Assistant/ChatDrawer.swift:10-86`, `:633-668`, `:778`; `ChatView.swift:163` |
| The Tasks tab is a placeholder | A calm empty line only | K `Kessik/App/Shell.swift:632`, `:659-661` |
| The Work tab is today's jobs list | Yes | K `Shell.swift:633`, `:653-657` |
| The agent activity view exists | Yes (K item 95 DONE) | K `Kessik/Features/Assistant/AgentActivityView.swift` |
| A job's sheet exists | `JobActivitySheet` (K item 95, 113 extends it) | K `Kessik/Features/Assistant/JobActivitySheet.swift` |
| The phone drawer file is being changed now | K item 105 IN FLIGHT owns `ChatDrawer.swift` and `Shell.swift` | `PASSOFF.md` row 105 |

### 1.1 Findings that shape the design

1. The primary thread already exists in the data: it is the Everything conversation. The work is to stop making other chats, not to make a new kind of chat.
2. The agent already forgets: its context is one topic, at most 24 messages, and a topic ends after 30 quiet minutes. "Autocompaction" is therefore not a fix for an overflow. It is what gives the never-ending thread a memory across topics, and it must respect taint, because the topic boundary is today's taint boundary.
3. A job's question and result are job output. If the agent read them into the primary topic, that topic would take `job_output` taint and lose `remember` and `propose_handoff`. The primary chat must show task news without putting job text into the primary model's context. That is the central design constraint of this scope.
4. The message list has no paging. A thread that never ends needs it.

## 2. What this is, and what this is not

This is:

- One primary thread for the owner (the Everything conversation), always on the Chat tab.
- A thread of its own for each task and job, listed in the Tasks tab, opened from a short line in the primary chat.
- Task news in the primary chat as short, code-built lines, with the job's question shown as data and answered from the primary chat.
- Compaction of the primary thread on the mini by a local model, under the taint rules.
- Migration of existing chats and of the drawer's Recents.

This is not:

- Voice mode (K item 70).
- New ways for a job to start or to be approved. Approval stays the signed card.
- Answering permission prompts or choice dialogs from the chat (the learned-autonomy rows, HS 205 to 211; K item 113 keeps them on "Open the terminal").
- The public edition's agent chat (K item 87). Section 7 says how it relates.
- Channels beyond how they relate (section 3.1, owner's call 1).
- Building anything.

## 3. Question 1: the primary thread

### 3.1 One per Mac, or one for the owner

| Option | Defense | Strongest argument against |
|---|---|---|
| (a) One for the owner: the Everything conversation of the assistant on the mini | The owner talks to one agent. The assistant and its store live on the mini only, so one store means one thread. Matches the owner's words exactly | If a second Mac ever runs an assistant, the owner would have two "primary" threads. Answer: each assistant has one; Kessik Home talks to one assistant |
| (b) One per saved Mac | Follows today's `ChatOutbox.decide`, which keys chats by Mac | Only the mini runs the assistant. A MacBook "primary thread" would be empty or confusing |

**Recommendation: (a).** The phone keys the primary thread by the assistant's host, as `ChatList` keys its seen marks today. The owner's words settle this.

How it relates to channels (K item 63, HS item 177). The owner decided on 2026-12-10 that each project gets a channel, and channels on the mini are conversations with their own chat. One primary thread conflicts with a separate chat per channel. The newest reference screenshot (the Tasks tab) groups tasks by channel and filters by channel, which fits both options below.

| Option | Defense | Strongest argument against |
|---|---|---|
| (c) Channels group tasks and work; they have no chat of their own. The agent scopes by repo when a request names one | One place to talk. The Tasks and Work tabs give each project its own view. Fits the owner's "not a new chat every time" | Reverses part of the 2026-12-10 channel decision. The scope rule of HS 177 (`propose_handoff` refuses another repo in a project channel) then applies only to a task thread made for that repo |
| (d) Keep a chat per project channel, with Everything as the primary | The reference has channel chats. Keeps HS 177 as built | Brings back "which chat am I in", which the owner just asked to remove |

**Owner's call 1, recommendation (c).** The owner's words settle "one primary thread", but they do not say whether the earlier channel decision still stands for chat. Under (c), HS 177's channel rows stay as the group key (icon, color, Purpose, repo) and the Purpose still reaches the local model in a task thread of that channel.

### 3.2 What the Chat tab shows

From the top: the shell's floating buttons; the primary thread, newest at the bottom, with day separators; older messages load when the owner scrolls up (paging, 150 at a time); the composer. There is no pen and no chat switcher. A quiet marker shows where the agent's memory is a summary (section 5.4). The greeting, brief and profile of K item 64 become messages of the primary thread (section 8), not a header above an endless thread.

New topic stays, as a quiet item in the Chat tab's top menu (not on the composer). It is the owner's way out of a tainted topic, and the taint error text already tells the owner to use it (HS `brain.py:226-227`).

### 3.3 The drawer's Recents, the pen and Recently deleted

| Option | Defense | Strongest argument against |
|---|---|---|
| (a) Remove the pen. Replace Recents with a place "Earlier chats" under More: the old plain chats, read only, with Recently deleted inside it | Nothing is lost; the owner can still read old chats; the drawer stays a list of places | One more place under More |
| (b) Fold old chats into the primary thread by time | One history | Mixes topics and taint of different chats; message ids interleave; the agent could see two old topics as one; cannot be undone |
| (c) Remove old chats from the phone; the mini purges them after 30 days | Simplest | Deletes the owner's history without a request |

**Recommendation: (a).** The owner's words settle the pen (no new chat each time). (a) is the least destructive way to treat the old chats. Search in the drawer moves into Earlier chats; search of the primary thread is a later row if the owner asks.

The mini enforces it too: a `send` with no chat id goes to the primary thread, not to a new chat (HS `cli.py:151` today). A send to an earlier chat is refused with a fixed error, so an old app build cannot fork the conversation again.

## 4. Question 2: tasks as threads

### 4.1 What makes a task thread

| Source | Thread made when | Thread taint at start |
|---|---|---|
| A job from the owner's own message (a hand-off card) | The card is approved (the job starts). A proposed card stays a card in the primary chat, because its approval is a signed tap | Clean; job events add `job_output` when the agent reads job text in the thread |
| A started suggestion from a board row or a repo state (K item 65) | Start | Clean |
| A started suggestion from mail or calendar (K item 65) | Start | Tainted with that source from the first message. Today's design opens "a new topic in the chat" for this; a thread of its own is better, because the primary topic never takes the taint |
| A task from the Tasks tab that the owner hands off (K item 66) | Hand off | Clean (the title is the owner's own words) |
| A job started outside the chat (a bridge job, a `/delegate` run) | The mini first sees its card or event | Clean |
| A task note that is not handed off | No thread. It is a row only | Not applicable |

A thread is one per task or job. A second job for the same task (a retry, "ask for changes") posts into the same thread.

### 4.2 Where a thread lives in the data

| Option | Defense | Strongest argument against |
|---|---|---|
| (a) A conversation of kind `task` per thread, linked to its job or task id | Reuses topics, taint, `send`, `conv`, hearts and uploads as they are. A mail read in a thread taints that thread only, never the primary topic | `convs`, `channels`, delete and purge must leave `task` rows out or treat them on purpose; each needs a test |
| (b) A `thread` column on messages inside the primary conversation | One table scan for the phone | A thread's taint would be the primary topic's taint, so one job read would lock the primary chat; the model context builder must filter by thread everywhere |
| (c) No stored thread: the thread verb (HS 192) builds a view from job events | No new storage | The owner's replies and the agent's answers inside a task have nowhere to live |

**Recommendation: (a).** The taint argument decides it. HS item 192's `thread` verb becomes a reader of this conversation (section 10).

### 4.3 What the primary chat shows for a task

The target, from the reference screenshots, drawn with Kessik's own pieces:

1. **After Start or approval.** One short agent line that the work has started, and directly above it a compact list of the tasks it started: one line each, with a small thread glyph, a bubble icon, the task title (one line, cut at the tail) and, only when the task needs the owner, a middle dot and "Needs input" in `Theme.warning`. No cards, no progress bars. A tap on a line opens the thread. Under the list, a quiet "Show tasks" link opens the Tasks tab. A proposed card that the owner approves collapses into this line once the job starts.
2. **When a task needs the owner.** An ordinary message in the primary chat. The task name is inline in the sentence as a link (bubble icon, underlined name, a small dot in the accent color while it needs input). The job's question follows, shown as the job wrote it, in a quote style.
3. **When a task finishes or is ready for review.** An ordinary message with the inline task link and the job's last line, at most two sentences, quoted.
4. **When the agent offers options** in its own replies: a short numbered list, its own pick marked with a one-line reason, then the fallback. This is a reply style rule for the agent's prompt, and the choices also come as chips (HS item 184).

How lines 1 to 3 are made, because of finding 3 in section 1.1:

| Option | Defense | Strongest argument against |
|---|---|---|
| (a) Code builds them from job and task data as display-only "notice" messages in the primary conversation. The job's question and last line are shown as data. The primary model's history leaves notices out and gets a fixed line per open task instead ("Task 6, repo kessik, waits for the owner's answer") | The primary topic never holds job text, so it keeps `remember` and `propose_handoff`. No model writes these lines, so they cannot invent a state | The wording is fixed and less natural than a model's |
| (b) The local model writes them in the primary topic | Natural words | Every job question taints the primary topic with `job_output`; the owner loses saving facts and starting work in the primary chat after each job update |
| (c) The local model writes them inside the task thread's topic (already tainted), and the text is copied to the primary chat for display only | Natural words with no taint in the primary topic | A model-written line shown as the agent's own words can misstate what the job asked; the copy rule needs its own boundary tests |

**Recommendation: (a)** for the build. (c) is a dial for later (section 9), once (a) has run.

Until HS item 108 lands, the mini knows only that a job waits, not what it asks. Then line 2 says that the task needs the owner, with the link, and the thread shows the question from the phone's pane read (K item 113).

### 4.4 How a reply reaches the task

From the primary chat. When a notice with an open question is the newest task notice, the composer shows a small target pill "Answering <task title>" with an x. A send while the pill shows goes to that task. With two open questions, the pill names the newest; a tap on another notice's link moves the pill to it. The x removes it, and the send then goes to the primary thread as usual. No model chooses the target: the pill is code, it is on screen before the send, and the owner's words go as typed. This is how "the agent routes the answer" looks to the owner, without a model in the route.

What a routed answer does:

- A plain question of a direct job: K item 113's checked send (the pane path), then a record of the owner's words in the thread and a short "Answered" notice in the primary chat. Later, HS item 108's `reply` verb takes the same text.
- A permission prompt or a choice dialog: no answer from the chat. The notice says the task needs the owner's decision in its thread, and the thread shows the signed controls when they exist (HS 108) or "Open the terminal". Auto mode (K 123, HS 217) makes these rarer.
- A task that does not wait on a question: the text goes into the task thread as the owner's message to the agent, in that thread's topic.

From inside a thread: the composer sends to that task by the same rules. While the job waits on a plain question, a send is the answer; otherwise it is a message to the agent about the task.

### 4.5 The thread view (reference screenshot A, mapped to K)

| Part | Kessik piece | Row |
|---|---|---|
| Back button at the leading side | The system back of a pushed page, or the close circle of the zoom cover | 93 |
| A centred pill: small task icon, title (one line, cut), and under it the state in its color plus an update count | The thread capsule of item 93, with a second line: state word (`Theme.warning` for Needs input, `Theme.online` for Ready for review, `Theme.textSecondary` for Working) and "N new" updates since the owner last opened the thread. A tap opens the task sheet (item 72) | 93, 72 |
| A round check at the trailing side that marks the task done | The finish check circle of item 93 | 93 |
| Body: the agent's messages as plain bubbles, the question first, then one short helper line with examples of the answer form | The agent activity view (item 95) as a stream. The helper line is the job's own text when it gives examples; Kessik adds none | 93, 95 |
| Composer with plus and microphone; a reply goes to the task | `PillComposer` (items 68, 69) bound to the thread; the send rules of section 4.4 | 93, 113 |

### 4.6 The Tasks tab (reference screenshot B, mapped to K)

| Part | Kessik piece | Row |
|---|---|---|
| Large title "Tasks" with the shell's top buttons | Item 66 | 66 |
| Today and All segments, a channel filter, a search button | Item 66 has the segments and search; the channel filter is new ("All channels" with a chevron, a `Menu`) | 66, 63 |
| Tasks grouped by channel; a group header with icon, name, count and a collapse chevron | `DisclosureGroup` per channel, with the channel icon and color of HS 177 | 66, 63 |
| A task row: a state ring (amber half ring for Needs input, green ring for Ready for review, a spinner ring for Working, the plain check circle for a note), the title in up to two lines, a relative time at the trailing side, and a second line with the state word in its color, a middle dot and the newest line from the task, cut | Item 66's row, extended. The newest line is the newest notice text of the thread (data, shown only on the phone) | 66 |
| A section of suggestions under the groups, with small source icons and a light-bulb on each row | Item 66's Suggested section with its source icons, moved under the groups | 66, 65 |
| A composer "Add a task..." with a microphone that makes a task | Item 66's add field (Return adds a note; Hand off starts work) | 66, 69 |

The rows of the Tasks tab are the threads plus the task notes. A tap on a row opens the thread with the zoom of item 93. Work (item 67) keeps outputs and review; its rows open the same thread.

## 5. Question 3: autocompaction

### 5.1 Where it runs

On the mini, in the assistant's worker, with the local primary model (`qwen3.6-35b` at 127.0.0.1, HS `agent/config.json:3`). No cloud model, no job, no Telegram, no bridge. The summaries live in the assistant's own database (mode 600 in a 0700 folder) and are written and read only there.

### 5.2 When it triggers

Two triggers, both after the reply is stored, never before it, and skipped while another turn waits (the owner never waits for a compaction):

1. **Overflow inside a topic.** When the open topic holds more than `history_messages` (24) messages, the oldest messages outside the window are folded into that topic's running summary, in batches of 12, so the model is called at most once per 12 messages.
2. **Topic end.** When a topic ends (30 quiet minutes or New topic), its running summary is finalized with the rest of its messages.

### 5.3 What it keeps, and how a turn uses it

A summary record: id, conversation, first and last message id, text (at most 1200 characters), taint (the taint of its topic at the time it was written, as a JSON list like `topics.taint`), model, time.

The summary prompt keeps: what the owner decided, what the owner said they want or do not want, open questions, promises the agent made, and tasks and jobs by id and title. It drops greetings, repeated text and tool output. It never saves facts (`remember` is not in its tool list; it has no tools).

A turn's context, in order: the system prompt; a code-built "Open work" section (open jobs and tasks with id, title and state, from data, with no job text); "Earlier in this chat": the newest finalized summaries whose taint is inside the current topic's taint, newest first, up to 3000 characters; the current topic's running summary; the last 24 messages. The taint rule is the one loved notes use today (HS `brain.py:20-22`): a summary of a mail topic never reaches a clean topic.

Facts stay as they are (one About me for all). Open tasks come from data each turn, not from summaries, so a summary can never make a finished task look open.

### 5.4 How the owner sees it

A quiet divider in the primary thread at the first message the agent no longer reads in full: a small `Theme.textTertiary` line "The agent keeps a summary of the messages above". A tap opens a read-only sheet with the summary text, from the mini, shown on the phone only. The owner still sees every message; compaction changes only the model's context. If a summary is wrong, the owner says so in the chat; editing summaries is not in this scope.

### 5.5 How it is tested

- HS assistant self-test, with a fake model: overflow makes one summary per 12 messages; a topic end finalizes; a turn's history is the summary plus the last 24; a failed or slow summary call leaves the turn unaffected (the raw window is used); caps hold; purge of a chat deletes its summaries.
- HS boundary self-test: a summary of a mail, calendar or job-output topic never appears in a clean topic's prompt; no summary text reaches the clean-room writer, the auditor, a job, a card, Telegram or the bridge; the summary model has no tools.
- A live check on the mini with the real model (the gate of the build row): 60 scripted turns over three topics; a preference stated in turn 3 is used correctly in turn 55; a mail read in topic 2 is not mentioned in clean topic 3.

## 6. Question 4: migration

On the mini, once (a `meta` marker, as items 177 and 184 do):

1. Everything is the primary thread. Its messages and topics stay where they are.
2. Plain chats (`channel IS NULL`) become earlier chats: listed by a new verb, readable, not writable. Recently deleted and the 30-day purge stay.
3. For each open job (proposed excluded), a task conversation is made and linked; the job's past events become its first notices. Finished and archived jobs get a thread on first open, not at migration.
4. Summaries are not made for old topics at migration. Compaction starts with the next topic.

On the phone:

1. `ChatTabState` loses the switch between chats; the Chat tab always shows the primary thread. The seen marks of other chats are dropped.
2. Recents becomes Earlier chats under More. The pen is removed. The drawer keeps its places.
3. A build older than the mini's change still works: a send with no id lands in the primary thread; a send to an old chat gets the fixed error, which the old build shows as a failed send.

## 7. Channels and the public edition

Under owner's call 1 (c), a channel is a group in Tasks and Work and a scope for a task thread made for that repo. The drawer's channel list of K item 63 becomes the channel filter of Tasks, and "New channel" makes a group. Under (d), K item 63 stays as written, and Everything is the primary.

The public edition (K item 87) talks to a user's own agent over the agent protocol. The same shape fits it (one primary thread per connected agent, task threads when the agent reports them), but nothing here changes that row now.

## 8. Question 5: rows that change, merge or are superseded

| Row | Change |
|---|---|
| K 12 (one chat with an in-place job card) | A proposed card stays in place in the primary chat; once the job starts, it collapses into a task line (new row K 128) and its detail moves to the thread. Add a dated note |
| K 13 (question card, quiet answer lines, reply) | The question card lives in the task thread. In the primary chat the question is a notice with the inline link and the composer target pill (K 128). The Deep review stays. Waits gain HS 219 |
| K 63 (channels) | Owner's call 1. Under (c): no chat per channel; the drawer list becomes the Tasks and Work channel filter and the group headers |
| K 64 (greeting, brief, profile) | The brief and the profile become messages in the primary thread (the brief once a day, the profile once a week), not a header above it. Source chips unchanged |
| K 65 (suggestion cards) | After Start, the card collapses into a task line with a "starting" chip and "Show tasks". A mail or calendar Start opens a tainted task thread, not a new topic in the primary chat. The Deep review of Start stays |
| K 66 (Tasks tab) | Takes the target layout of section 4.6: groups by channel, the channel filter, the state rings, the relative time, the second line with state and newest line, suggestions under the groups. Its rows are threads plus notes. Waits gain HS 219 |
| K 72 (task sheet) | Unchanged in content; it is the detail behind the thread pill. Add the "Ready for review" state |
| K 93 (link and zoom into the thread) | Takes the thread layout of section 4.5. Links become inline task names in notices and task lines, not link rows under a paragraph. The state word shows only when the task needs the owner ("Needs input", "Could not finish"). Waits: HS 219 replaces HS 192 |
| K 110 follow-ups | Audit findings 2 (Undo of the chat on screen) and 5 (refresh race across a Mac change) are retired by K 127, which removes chat switching. The 60-line drawer copy stays owed |
| K 113 (answer from the sheet) | Unchanged send path. It gains a second caller: the composer target pill (K 128). The thread view replaces the sheet as the main place for the reply field |
| K 114 (Answer opens the chat at the question) | Superseded by K 128: Answer opens the task thread, or sets the target pill in the primary chat |
| K 122 (waiting, not working) | Unchanged. Its state feeds the task line and the ring: waiting is "Needs input" |
| K 124 (last message above the composer) | Unchanged. It applies to the primary thread and the task thread. Never at the same time as K 127 (same files) |
| HS 192 (refs and a thread verb) | Superseded by HS 219, which stores threads as conversations and makes notices with refs |
| HS 216 (no second job for a waiting job) | Unchanged. Its plain reply about a waiting job is now backed by the notice and link in the primary chat |
| HS 108 (question hooks and reply) | Unchanged. Its question text feeds the notice; its `reply` verb is the later answer path |

## 9. Dials

Each one goes into `agent/config.json` (`assistant`) on the mini or a constant in one Kessik file, never written twice.

| Dial | Default | Where |
|---|---|---|
| Messages in the model's window | 24 (today's `history_messages`) | HS config |
| Compaction batch | 12 messages | HS config |
| Running summary cap | 1200 characters | HS config |
| "Earlier in this chat" budget | 3000 characters | HS config |
| Topic idle end | 30 minutes (today's `TOPIC_IDLE`) | HS config (move it from `store.py`) |
| Phone page size | 150 messages | K, one constant |
| Job question shown in a notice | at most 600 characters, quoted | HS config |
| Job last line shown in a notice | at most 2 sentences or 280 characters | HS config |
| Model-written notices (option 4.3 c) | off | HS config |
| Task lines in one compact list | at most 6; more as "and N more" | K, one constant |

## 10. Proposed rows

Numbers are the next free ones today. The board writer renumbers if they are taken.

### 10.1 home-server board

| # | Task | Tier | Waits on | Files it owns | Gate |
|---|---|---|---|---|---|
| 218 | Make Everything the one primary thread: a send with no chat id goes to it, earlier chats are read only, and messages page | Default (Opus 5.5) | - | agent/assistant/store.py, agent/assistant/cli.py, eval/assistant_selftest.py | assistant-test: a send with no id lands in the primary; a send to an earlier chat is refused; `conv` pages with `before` and `limit`; the migration marker runs once |
| 219 | Give each job and handed-off task its own thread, and post code-built task notices with refs in the primary thread | Default (Opus 5.5); Deep review | 218, 216 | agent/assistant/store.py, agent/assistant/jobs.py, agent/assistant/brain.py, agent/assistant/cli.py, eval/assistant_selftest.py, eval/boundary_selftest.py | assistant-test and boundary-test: notices never enter the primary model's history; the "Open work" section holds no job text; a mail suggestion's thread is tainted and the primary topic is not; `convs`, `channels`, delete and purge treat task threads on purpose; a recorded answer is stored as the owner's words |
| 220 | Compact the primary thread on the mini with the local model, under the taint rules | Default (Opus 5.5); Deep review | 218, 216 | agent/assistant/compact.py, agent/prompts/compact.md, agent/assistant/store.py, agent/assistant/brain.py, agent/assistant/worker.py, agent/assistant/cli.py, agent/config.json, eval/assistant_selftest.py, eval/boundary_selftest.py | the tests of section 5.5 and the live check on the mini |
| 221 | Reply style in the primary chat: one short line after a start, numbered options with the agent's pick and the fallback | Mechanical (Sonnet 5.5) | 216 | agent/prompts/assistant.md, eval/assistant_selftest.py | assistant-test on fixed replies |

219 and 220 both name `store.py`, `brain.py` and `cli.py`; they never run at the same time. Run 219 first.

### 10.2 Kessik board

| # | Task | Tier | Waits on | Files it owns | Gate |
|---|---|---|---|---|---|
| 126 | Phase 1: the new task UI on the phone alone: the Tasks tab, the task thread, and task lines in the chat (section 14.2) | Default (Opus 5.5) | 105 (in flight, `Shell.swift`) | see section 14.2 | see section 14.2 |
| 127 | Make the Chat tab the one primary thread: no pen, Earlier chats under More, New topic in the top menu, and paging | Default (Opus 5.5) | 105, HS 218; never with 124 | Kessik/Features/Assistant/ChatDrawer.swift, Kessik/Features/Assistant/AssistantView.swift, Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/ChatOutbox.swift, Kessik/Features/Assistant/AssistantModels.swift, Kessik/App/Shell.swift, KessikTests/AssistantTests.swift, KessikTests/EditionTests.swift | Kessik gate; screenshots of the Chat tab, the drawer and Earlier chats |
| 128 | Show tasks in the primary chat as task lines and inline task messages, and route the owner's answer with the target pill | Default (Opus 5.5); Deep review of the answer route | 127, HS 219, 113, 122 | Kessik/Features/Assistant/TaskLine.swift, Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Assistant/HandoffCardView.swift, KessikTests/TaskLineTests.swift, project.yml | Kessik gate; a test that a send with the pill goes only to the named task and a send without it goes to the primary; screenshots of the compact list, a needs-input notice and the pill |
| 129 | Show the compaction marker and its summary sheet | Mechanical (Sonnet 5.5) | 127, HS 220 | Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AssistantModels.swift | Kessik gate; screenshot of the marker and the sheet |

K 66 and K 93 stay their own rows with the changes of section 8; K 93 waits on HS 219 and K 128 (shared `ChatView.swift`). K 126, 127, 128 and 129 share `ChatView.swift` with lane C (rows 13, 19, 34, 42, 47, 48), 64, 65, 86, 93, 124; the "Files it owns" check keeps them apart.

Order, by phase (section 14): phase 1 is K 126 alone, today. Phase 2 is HS 218, then K 127 (after K 105) with HS 219, then K 128. Phase 3 is HS 220 and K 129. The rest of K 66 and K 93 follow on the phase 2 data. HS 221 can run any time after HS 216.

## 11. Hazards

1. **Job text in the primary context.** If a notice reaches the model's history, every job update taints the primary topic. HS 219's boundary test is the guard.
2. **Summary across taint.** A summary written in a tainted topic and read in a clean one would carry mail text into a topic that can save facts and start work. The subset rule and its boundary test are the guard.
3. **A wrong answer target.** The owner's words going to the wrong job are silent and can do real work. The target is code, visible before the send, and K 128's Deep review checks it.
4. **A fake question.** A job can print text that looks like a question or a dialog. The notice shows it as a quote of the job; it carries no controls but the target pill; K 113's classifier still decides whether a send is allowed.
5. **Files in flight.** K 105 owns `ChatDrawer.swift` and `Shell.swift` now; K 127 waits for it.
6. **Old app builds.** A build that sends with no chat id expects a new chat; HS 218 must return the primary's id in the same field so the old build shows the reply.
7. **The local model's load.** Compaction runs after the reply and is skipped while a turn waits, so it never delays the owner.
8. **Growth.** One thread grows without end; paging on the phone and the indexes on the mini must keep the newest page fast. HS 218 checks a 20000-message chat in its self-test.
9. **Summary mistakes.** A summary can be wrong. It never writes facts, open work comes from data, and the owner can read it from the marker.

## 12. Owner's calls

- **1. Channels and the primary thread.** (c) channels become groups and filters of Tasks and Work with no chat of their own, or (d) each project channel keeps its own chat. Recommendation: (c), because the owner asked for one place to talk and the reference Tasks tab already groups by channel.

Every other question above is decided on the owner's behalf from the owner's words: one primary thread for the owner; no pen; old chats read only under Earlier chats; task threads as their own conversations; code-built task notices; the answer routed by a visible target, not by a model; compaction on the mini with the local model under the taint rules; a quiet marker the owner can open.

## 13. Not verified

- The number of existing plain chats and their size on the mini (the database is in the agent user's 0700 folder).
- How often the local model can summarize 12 messages within the time between turns on the mini under load.
- Whether `fullScreenCover` with a zoom can start from an inline link inside a text bubble; item 93 tests it, and falls back to the whole bubble as the source.

## 14. Phases (added the same day: the owner asked to start the new UI at once)

### 14.1 The phases

| Phase | What | Rows | Server change |
|---|---|---|---|
| 1 | The new task UI on the phone alone: the Tasks tab layout, the task thread view, and compact task lines in the chat, all on data the phone reads today | K 126 | None |
| 2 | One primary thread, task threads as conversations, code-built task notices with the job's question, and the answer routed by the target pill | HS 218, HS 219, K 127, K 128; then the rest of K 66 and K 93 | Yes |
| 3 | Autocompaction and its marker | HS 220, K 129 | Yes |
| Any time | Reply style in the primary chat | HS 221 | Prompt only |

Phase 1 changes what the owner sees today. Phase 2 moves the data behind it, and the phase 1 views read the new fields when they arrive, with no new layout.

### 14.2 Row K 126, ready to build

**126. Phase 1 of the new task UI: the Tasks tab, the task thread and task lines in the chat.**

**Model: Default (Opus 5.5). Lane BT. Waits on 105 (IN FLIGHT, owns `Kessik/App/Shell.swift`).**

**Who you are and what to read first.** You are the builder of item 126 on the Kessik board. Read this section, then sections 4.3, 4.5 and 4.6 of this document (the target layouts), then `Kessik/App/Shell.swift` (the Tasks route, `.tasksNotice`), `Kessik/Features/Assistant/ChatView.swift` (the card rows), `AgentActivityView.swift`, `JobActivitySheet.swift`, `JobsView.swift` (how the jobs list loads), `AssistantStyle.swift` (`JobLook`, read only), and `AssistantModels.swift` (`Assistant.Job`, `Assistant.Card`, `AssistantRequest.verbs`). The tasks verbs on the mini are documented in HS `agent/assistant/cli.py` lines 43 to 47 (read only).

Session rules: files in plain text with no em dashes, no contractions, no emojis and straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius. Commit only your own files, by name. No Co-Authored-By trailer and no "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`. Do not push.

**Why this exists.** The owner wants the reference layout now: one chat with short task lines, and the detail of each task in its own thread in the Tasks tab. The server work that completes it (phase 2) takes longer. This row builds the views on the data the phone already reads, with a named fallback for each missing piece.

**Data it may use, and nothing else.** No home-server file changes. Only verbs the mini already answers:

- `jobs` and `archived-jobs`: id, session, repo, path, tier, model, task, status, last event, update time (`Assistant.Job`).
- The cards on chat messages (`Assistant.Card`): id, repo, task, status, last event.
- `tasks`, `task-add`, `task-finish` and `task-del` (HS item 178, DONE). Add these four to `AssistantRequest.verbs`; the mini already allows them.
- The phone's own seen record (as `ChatList` keeps one) for the update count.

**What it builds.**

1. **One state mapping**, `TaskLook` in `TaskLine.swift`, from the job status, with tests. `approved` and `started` are Working (spinner ring, `Theme.textSecondary`). `waiting` is Needs input (amber half ring, `Theme.warning`). `finished` is Ready for review (green ring, `Theme.online`). `failed` is Could not finish (`exclamationmark.circle`, `Theme.danger`). An own task note is the plain check circle. `proposed` and `rejected` are not tasks: they never get a line or a row. A task title is the first line of the job's task text, cut at 80 characters; the repo is the group.
2. **The Tasks tab**, `TasksView.swift`, in place of `.tasksNotice` in `Shell.swift` (a one-line route change only). The large title. Today and All segments (Today: jobs that work or need input, jobs that changed today, and notes due today or with no date; All: everything not archived). A filter `Menu` by group ("All projects" and each repo). A search button that filters titles. Groups: one `DisclosureGroup` per repo with the icon and color that `RepoLook` gives today, the name, a count and the chevron, plus a group "Your tasks" for notes with no repo. A row: the state ring; the title in up to two lines; the relative time of the last change at the trailing side ("now", "1m", "5h", "3d"); a second line with the state word in its color, a middle dot and the last event, cut to one line. At the bottom, a pill field "Add a task..." whose Return calls `task-add` (a note; no work starts), with an optimistic row and an inline "Try again" on failure. A note row has the finish circle (`task-finish`, inline Undo for 8 s) and a trailing swipe Delete (`task-del`, inline Undo). Loading uses `SkeletonRows`; empty and offline use `CalmState`.
3. **The task thread**, `TaskThreadView.swift`, pushed from a Tasks row or a task line. A back button. A centred pill with a small task icon, the title (one line, cut) and under it the state word in its color plus "N new" when the job changed since the owner last opened it (the phone's seen record; with no record, nothing). A round check at the trailing side for an own task note only (`task-finish`); a job shows no check in phase 1, because the mini has no verb for it that this row may use. Body: the owner's request (the job's task text) as the first bubble, then the agent activity view of item 95 (state, step, update time, and the quiet "Open the terminal" link while the job can have a session). At the bottom, a composer "Reply to this task" with the plus and microphone places. In phase 1 it is shown and disabled, and while the job needs input a line under it says "Replies to a task come in a later update. To answer now, open the terminal." If item 113 lands first, its send replaces the disabled state for a plain question; this row does not build that.
4. **Task lines in the chat**, `TaskLine` used by `ChatView.swift`. A message whose card status is past approval (`approved`, `started`, `waiting`, `finished`, `failed`) draws as one compact line in place of the full card: a thread glyph, a bubble icon, the title cut to one line, and a middle dot with the state word only for Needs input and Could not finish. Consecutive such messages draw as one compact list. Under a list, a quiet "Show tasks" link switches to the Tasks tab. A tap on a line pushes the task thread. A `proposed` card keeps today's full card with its approve and reject buttons, unchanged. A `rejected` card keeps today's look.
5. **The needs-input line** at the end of the chat. For each job in the jobs list that is `waiting`, the phone draws one line (not a stored message): the bubble icon, the underlined title as a link, a small dot in the accent color, and "needs your input." The question text is not available in phase 1, so the line shows the state only. A tap opens the thread.

**What is fixed, and what it must not change.**

- The approval paths: `card-approve`, `card-reject`, `JobStart`, and everything that signs or starts a job stay as they are. A proposed card is drawn and behaves exactly as today. A test proves it.
- The signed paths (the item 56 key rule, `BridgeLink`) are not touched.
- Row 110's guards stay: `ChatTabState.aimSend`, `beginDelete` and `endDelete`, the rule that a chat being deleted cannot take a send, and the drawer's Recents and Recently deleted. Phase 1 does not remove the pen or Recents (that is K 127).
- No line, link, ring or thread control can start, approve, push or reply to a job.
- Job text (the task text, the last event) is shown on the phone only and is never sent to any verb.
- Files of rows in flight are not touched: `HandoffCardView.swift`, `AssistantStyle.swift` and `JobStart.swift` (item 122), and `ChatDrawer.swift` (item 105). `Shell.swift` gets only the one-line Tasks route, after item 105 lands.

**Files it owns.** `Kessik/Features/Assistant/TasksView.swift` (new), `Kessik/Features/Assistant/TaskThreadView.swift` (new), `Kessik/Features/Assistant/TaskLine.swift` (new), `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/AssistantModels.swift`, `Kessik/App/Shell.swift` (one line), `KessikTests/TaskUITests.swift` (new), and `project.yml` (the new test file in the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`, nothing else). Check these against every IN FLIGHT row on both boards before starting. It never runs at the same time as 64, 65, 66, 86, 93 or 124 (same files).

**Do these, in order.**

1. Check your own model against the header line. If they differ, stop and say so. Confirm item 105 is DONE; if not, stop.
2. `TaskLook` and its tests (every status, the title cut, proposed and rejected give no task).
3. The four verbs and the `Assistant.Task` model.
4. `TaskLine` and the chat change, with a test that a proposed card still draws the full card with its buttons and that a started card draws a line.
5. `TasksView` and the route.
6. `TaskThreadView`.
7. The screenshots below. Look at each one.

**Gates.**

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```

Green: the first exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; the second exits 0; the check is clean. Screenshots under the session scratchpad as `row-126-*.png`, dark and light, default size and AX5: the Tasks tab with groups and each state; the empty Tasks tab; a task thread that needs input; a chat with a compact list of three task lines and a needs-input line; and a chat with a proposed card (unchanged).

**Not in scope, whoever asks.** Any home-server file. The primary-thread move, Earlier chats and removing the pen (K 127). The job's question text, inline links inside agent sentences, the target pill and any reply send (K 128, K 113). The zoom transition (K 93). Suggestions under the groups (K 65, K 66). Channels as groups beyond the repo (owner's call 1, K 63). Compaction (K 129).

**Hand back.** Append `## Close-out, <date>` to this item's file: the model, the branch, what changed, the screenshots, and what is owed.

### 14.3 Rows that phase 1 absorbs or changes

| Row | Effect of K 126 |
|---|---|
| K 66 (Tasks tab) | K 126 absorbs the layout: title, segments, filter, search, groups, rows, state rings, the add field, finish and delete. K 66 keeps the Suggested section, Hand off, Rename, Move, the collapsed Done group, the hint lines and channel groups, and reads its waits again after K 126 |
| K 93 (thread) | K 126 absorbs the thread view's layout (pill, check, body, composer place). K 93 keeps the zoom, the inline links from refs (phase 2 data) and the reply send |
| K 114 (Answer opens the chat at the question) | Superseded in phase 2 by K 128. Phase 1 changes nothing in it |
| K 124 (last message above the composer) | Not absorbed. K 126 changes chat rows, not the scroll insets. 124 stays and never runs at the same time as 126 |
| K 12 (in-place job card) | The started card becomes a task line in K 126. K 12's bridge start is unchanged |
| K 72 (task sheet) | Unchanged; later it opens from the thread pill |
| K 65 (suggestion cards) | Unchanged in phase 1 |
| K 13 (question card) | Unchanged in phase 1; phase 2 moves it into the thread |
| K 122 (waiting, not working) | Unchanged; K 126 reads the status it sets |

## 15. Answers (2026-12-10)

- **Owner's call 1, channels:** (c). The owner's words: "go with your recommendation on channels". A project channel is a group and a filter in Tasks and Work, and the scope of a task thread made for that repo. It has no chat of its own. Everything is the one primary thread.
- **The primary thread's top bar (owner, 2026-12-10):** no title, no three-dot menu, no delete of the primary thread, and no write (new chat) button. This replaces section 3.2's "New topic stays, as a quiet item in the Chat tab's top menu": there is no top menu. A topic still ends by itself after 30 quiet minutes, and a mail or calendar task runs in its own thread (section 4.1), so the primary topic rarely takes a taint. The taint error text that tells the owner to start a new topic (HS `brain.py:226-227`) changes in HS item 219 to say the topic clears by itself, or to start the work as a task. The top of the Chat tab keeps only the shell's floating controls (the drawer button, and the shell's own controls at the trailing side).
