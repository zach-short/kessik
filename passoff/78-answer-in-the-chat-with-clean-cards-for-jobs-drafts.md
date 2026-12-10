# 78. Answer in the chat with clean cards for jobs, drafts, facts and health

*Opened 2026-12-10, from the owner's review of the build on the phone.*

**Model: Default (Opus 5.5). Lane AA. Waits on 77, /Users/zachshort/Developer/home-server/passoff/README.md item 187.**

## Who you are and what to read first

You are the builder of item 78 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item.

Read these first, in this order:

1. This file, all of it.
2. The close-out of home-server item 187 (`/Users/zachshort/Developer/home-server/passoff/187-*.md`, read only): the `view` field on assistant messages and its fixed values.
3. `Kessik/Features/Assistant/ChatView.swift`, `AssistantModels.swift` (the verb allowlist and replies), `JobsView.swift`, `DraftsView.swift`, `FactsView.swift`, `HealthSheet.swift`, `AssistantStyle.swift` (status chips).
4. The prototype board "Kessik Home, v2": the Active jobs, Drafts, About me and Health digest cards.

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

The owner wants the Chat tab to be the one place they ask things: "what jobs are running", "any drafts", "what do you know about me", "health digest". Today the answer is plain text, or they must open another tab. The answer should come back as a clean card inside the chat, like a calm assistant app does it.

## What is fixed

- The card data never passes through the model. The assistant message carries only a `view` name from a fixed set (`jobs`, `drafts`, `facts`, `health`; see item 187). The phone fetches the card's data with the existing verb (`jobs`, `drafts`, `facts`, `health`) and draws it natively. An unknown `view` draws nothing.
- A card shows a title, a short muted note (for example the count or "checked just now"), and up to five rows, each with a status dot, a title, one muted line and a status chip from `AssistantStyle`. A "See all" row opens the existing full page (Jobs, Drafts, Facts or the health sheet).
- A card never has an approve, send or delete button. Approvals stay on the existing signed card flow.
- An empty chat shows four starter chips: Active jobs, Drafts, About me, Health digest. A tap sends that text as a normal message.
- A card refreshes when it appears and on pull to refresh of the chat; it does not poll.
- Use `Theme` tokens. The assistant's text sits in a soft bubble; the user's text in the accent bubble the build already has.

## Do these, in order

1. Decode `view` on conv messages (optional field, unknown values ignored).
2. Build `ChatCardView` with the four kinds, each fed by its verb, with loading, empty and error states from `PageState`.
3. Render it under the assistant message that names it. Add the starter chips to the empty chat.
4. Tests: decode with and without `view`, an unknown `view` draws nothing, each kind maps to the right verb, no card kind exposes an action that changes data.
5. Gate, then the close-out.

## Ask before building

Nothing.

## Not in scope, whoever asks

- Any data inside the model's text or inside `view`.
- New verbs on the mini (item 187 owns the server side).
- The task sheet (item 72) and choices chips (item 73).

## Hand back

Same gate as item 77. Append a `## Close-out, <date>` section to this file. Commit by name.
