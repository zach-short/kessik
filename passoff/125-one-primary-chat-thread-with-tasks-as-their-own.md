# 125. One primary chat thread, with tasks as their own threads in the Tasks tab

*Opened 2026-12-10, from the owner, with screenshots of the reference app (private; do not copy their text). The owner's words: "notice that i stay in the primary chat and then the tasks are their own sub chat in the tasks tab. i want this behavior. not a new chat everytime. there should be one primary thread that autocompacts when it gets too large".*

**Model: Default (Opus 5.5). Lane BS. Scope first. Waits on nothing for the scope.**

## Who you are and what to read first

You are the scoper of item 125 on the Kessik board. Read `/Users/zachshort/.claude/skills/scope/SKILL.md` (read only) and follow it. Then read, in order: `docs/design/duet-gap-2026-12-10.md` and `docs/design/reference-observation-2026-12-10.md` (the reference behavior, already written in this repo's words), `passoff/110-make-the-chat-tab-only-a-chat.md` (the drawer with Recents and the new-chat pen, landed today), and the open rows that touch tasks and threads: `passoff/64-*.md`, `65-*.md`, `66-*.md`, `72-*.md`, `93-*.md`. Then the chat model in Kessik (`Kessik/Features/Assistant/ChatDrawer.swift`, `ChatView.swift`, `AssistantModels.swift`) and the conversation store and model context on the Mac (home-server, read only: `agent/assistant/`, the conversation files and how a turn builds its context).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data; never copy text from the owner's screenshots.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.

## Why this exists

The owner talks to one agent. A new chat for each request scatters context and makes the owner manage threads. The reference keeps one primary thread: requests start there, and each task (a suggestion that was started, a job) gets its own thread in the Tasks tab, with a small line in the primary chat that links to it. The primary thread never ends; when it gets long, older turns are compacted so the agent keeps working.

## The scope must answer

1. The primary thread: one per Mac or one for the owner; what the Chat tab shows; what happens to the drawer's Recents, the new-chat pen and Recently deleted from item 110 (keep as history, fold into the primary thread, or remove). Recommend one.
2. Tasks as threads: what makes a task (a started suggestion, a job, a handoff), where its thread lives (Tasks tab, item 66), what the primary chat shows for it (a compact line with its state and a link, items 65 and 93), and how a reply inside a task thread reaches that task.
3. Autocompaction: where it runs (the Mac assistant, a local model, per the privacy boundary: chat text stays on the mini and goes only to local models), when it triggers (size or turns), what it keeps (facts, open tasks, the last turns), how the owner sees it (a quiet marker in the thread), and how it is tested.
4. Migration: the existing chats on the Mac and the phone's Recents.
5. Which open rows change, merge or become superseded (64, 65, 66, 72, 93, 110's follow-ups, 124), and the new rows on both boards with tiers.

Every option carries a recommendation. Mark a question **owner's call** only where the owner's words above do not decide it.

## Not in scope

- Building anything. Voice mode. Channels (item 63) beyond saying how they relate.

## Hand back

Write `docs/design/primary-thread-and-task-threads-2026-12-10.md`, commit it naming the file, and report the recommendations, the owner's calls and the proposed rows.

## Sign-off, 2026-12-10

Scoped by Opus 5.5 on `row-125-scope` (6e93589): `docs/design/primary-thread-and-task-threads-2026-12-10.md`. Decided on the owner's behalf (kessik-vision memory): one primary thread for the owner (Everything), old chats read only under Earlier chats, tasks as their own threads, code-built task notices, the answer pill set by code, compaction on the mini with the local model and topic taint. One owner's call stays open: whether project channels keep a chat of their own (recommended: no; channels become groups and filters). Rows written: Kessik 126 to 129, home-server 218 to 221.
