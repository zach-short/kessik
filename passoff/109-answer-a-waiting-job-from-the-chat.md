# 109. Answer a waiting job from the chat

*Opened 2026-12-10, from the owner's direction on item 104's open question.*

**Model: Default (Opus 5.5), scope first; Deep review of the scope. Lane BC. Waits on nothing for the scope.**

## Who you are and what to read first

You scope this item. Write no code. Read, in order: this file; `passoff/104-open-a-job-s-activity-not-its-terminal.md` (the job activity sheet and its "Answer" button); `docs/design/agent-places-and-settings-2026-12-10.md` (sections 2.2 and "Answers, 2026-12-10": the live `/model` verb is the precedent of a fixed command sent into a job's session); `docs/design/calm-workflow-2026-12-10.md`; the home-server bridge job code (`/Users/zachshort/Developer/home-server/bridge/`, read only) for how a job's tmux session is found and how a prompt state is read.

Session rules, restated here because this prompt may be pasted alone:
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- The home agent never approves a permission prompt on its own. Voice never approves. A quick-reply chip never approves.
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

When a Claude Code job stops for input (a question from Claude, or a permission prompt), the owner today must open the job's terminal and type there. The owner wants to answer in the agent chat instead: the chat shows what the job asks, the owner replies in the chat, and the agent carries that reply to the job. The terminal stays available but is never needed for a normal answer.

## The scope must answer

1. How the mini reads what a waiting job asks (the question text or the permission prompt and its options) and shows it in the chat, as a card or a message.
2. How the owner's reply reaches the job. The line that must hold: the job receives the owner's own words or the owner's own choice, never text the model wrote. Compare a fixed bridge verb that sends the owner's typed text verbatim, and one that sends only a chosen option number for a permission prompt.
3. Permission prompts. The binding rule is that the agent never approves on its own and a chip never approves. Propose how an owner's explicit choice in the chat counts as the owner's approval (for example, a card with the prompt's options and the owner's tap, signed like the job start), and say which prompts must still need Face ID.
4. Free-text answers that the model helps to word: may the agent draft a reply for the owner to edit and send? Recommend.
5. A tainted chat (one that read mail): can it carry a job answer at all?
6. What "Answer" on the card does after this lands (opens the chat at the job's question), and what the activity sheet shows.
7. The rows to write, on both boards, with tiers, files and waits.

Each option carries a recommendation. Mark a question only the owner can answer as **owner's call**.

## Not in scope

Building any of it. Changing what a job may do without a prompt. Any path where the model alone answers a permission prompt.

## Hand back

Write `docs/design/answer-jobs-from-chat-2026-12-10.md`, commit it naming the file, and append a `## Close-out, <date>` section to this file with the open questions.
