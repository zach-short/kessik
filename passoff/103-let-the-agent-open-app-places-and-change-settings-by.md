# 103. Let the agent open app places and change settings by card

*Opened 2026-12-10, from the owner's request of the same day.*

**Model: Default (Opus 5.5). Lane AW. Scope first. Waits on nothing for the scope.**

## Who you are and what to read first

You scope item 103 on the Kessik board (`PASSOFF.md`). You write a scope document, not code. Read:
1. This file.
2. Home-server item 187 (`/Users/zachshort/Developer/home-server/passoff/187-*.md`, read only, with its audit): the model already names one of four fixed card views (jobs, drafts, facts, health) with a `View:` line, and the phone opens that card. That is the closest precedent.
3. `Kessik/App/Shell.swift` (`ShellPlace`, `ShellRoute`, the drawer and the sheets), the Settings screens, `Kessik/Features/Guides/Guides.swift`, and Kessik items 40 (deep links), 65 (the first actionable card, with Hide and Start), 98 (the card action machinery in `ChatCardView.swift`) and 92 (Settings).
4. `docs/design/reference-observation-2026-12-10.md` (the chat-first decision).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves. The agent sends nothing and spends nothing without the owner's tap.
- Mail, calendar, messages and facts stay on the mini and go only to local models.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.

## Why this exists

The owner said on 2026-12-10: "i also want for the agent to be able to control the settings on the phone and perform tasks if possible. like if i say show me where the help section is it proposes a card to take me to that section if possible". Kessik Home is chat-first: the agent should be the way to reach any part of the app, and to change a setting, with a card the owner taps.

## What is fixed

- The agent proposes; the owner taps. A place card opens a place on tap. A settings card changes a setting only on the owner's tap, shows the old and the new value, and can be undone.
- The agent names places and settings from a closed list that the phone publishes (like item 187's four views). Free text from the model never becomes a route, a URL or a setting key. An unknown name shows nothing.
- Security settings are never on the list: Face ID and approval levels, approval keys and their pins, permissions, the breaker, login and SSH keys, privacy and taint settings. The scope names the full deny list.
- A tainted topic (one that read mail, a calendar or a file) may still propose a place card (it carries no data). Whether it may propose a settings card is a question for the owner.

## The scope must answer

- The list of places (every drawer place, sheet, Settings page and Guides section) and the list of settings that are safe to offer, each with its current owner row.
- How the phone tells the mini what the list is (sent with each turn, or fixed in the mini's prompt), and how the model names an item (a `Place:` line like item 187, or a tool call). The cost in prompt tokens.
- The card forms (place card, settings card), built on item 98's actions.
- "Perform tasks if possible": which other phone actions could follow the same pattern (for example start a new chat, open a job's terminal), and which must not.
- The rows to write: home-server (the model side) and Kessik (the routes and cards), with their waits (item 40 for deep links, item 65 for the first actionable card).
- Questions for the owner, each with a recommendation.

## Hand back

Write `docs/design/agent-places-and-settings-2026-12-10.md` (the scope document), commit it with this file's close-out, naming both files. Do not edit `PASSOFF.md` or `HANDOFF.md`. Do not write the new rows yourself: list them in the document; the board runner writes them. Run `scripts/check-public.sh` before the commit.

## Owner direction, 2026-12-10 (later)

The owner added: "change x task to opus", "change x task's thinking mode" (the agent proposes which mode), "turn on dark mode", "show me archived chats". And the key rule, verbatim: "its important though that i want to try and not just hard code things under the hood everytime i want a feature like this but that the agent looks through the app and see what it can access which should be everything and finds a way to do that thing if possible".

So the scope designs a discoverable surface, not a hand-kept list: each place, setting and action is described once where it is defined (App Intents or a Swift registry, compared), with its parameters, allowed values and safety class; the phone sends that manifest to the mini; the model finds the item and proposes a card; the owner taps. A new feature that registers is reachable with no change on the agent side. The safety class, not omission, enforces the deny list. Actions on mini-side objects (a job's model tier and effort) are in scope.
## Close-out, 2026-12-10

Scoped on 2026-12-10 by Opus 5.5 (the assigned Default tier), on branch `row-103-scope`. The scope document is `docs/design/agent-places-and-settings-2026-12-10.md`. It takes in two owner directions that came during the scope: the worked examples ("turn on dark mode", "show me archived chats", "change x task to opus", "change x task's thinking mode") and the rule that the agent finds what the app can do, with no agent-side code for each new feature.

- Design: one Swift registry (`AgentSurface`), derived from the existing enums through exhaustive switches, with a safety class on every entry (`open`, `change`, `act`, `signed`, `deny`). The deny list is in the registry with class `deny`, not left out. App Intents is a later adapter (row K-D), not the source.
- Wire: the phone sends the manifest when its hash changes (`surface-set`); each turn carries an index of about 380 tokens; the model reads a full entry with `app_lookup` and proposes with `propose_app_card`; the message stores `surface` or null.
- Ground truth found: Kessik Home has no chat archive (Recently deleted, 30 days); Appearance is `dark`, `light` or `system`, default `dark`, applied at the app root; a job's tier changes only while its card is `proposed`; effort is in no job spec today.
- Rows proposed (section 8): HS-A, K-A, K-B, HS-B, K-C, K-D. Items 40 and 65 are file locks, not waits.
- Questions for the owner: section 9, nine questions, each with a recommendation.

`scripts/check-public.sh` ran before the commit. No code changed.
