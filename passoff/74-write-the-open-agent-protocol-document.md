# 74. Write the open agent protocol document

*Opened 2026-12-10, from design row P1 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5); Deep review of the key and forced-command rules. Lane Z. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 74 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, the "Answers" section (answer 6, the protocol document), section 5.7 and 6 (privacy and scope rules the protocol must keep), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `/Users/zachshort/Developer/home-server/agent/assistant/cli.py` (the forced-command entry point: how a request in `SSH_ORIGINAL_COMMAND` is parsed, the verb table, the reply shapes; read only).
4. `/Users/zachshort/Developer/home-server/scripts/16-assistant.sh` (how the key is installed with `restrict,command=...`; read only) and `/Users/zachshort/Developer/home-server/bridge/kinds.py`, `bridge/signature.py` (action levels and signed approvals; read only).
5. `Kessik/Features/Assistant/AssistantLink.swift` and `BridgeLink.swift` (how Kessik Home calls the mini today), and `docs/` in this repository for the house style of a public document.
6. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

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

Kessik Home talks to the home agent through a small set of verbs over SSH. Zach wants the public edition to talk to any home agent the same way, so a user can connect their own agent the way Kessik Home connects to the mini. This item writes that contract down as an open document, in the public repository, with no home-server specifics. The document is the reference for items 75 and 76 and for anyone who builds an agent for Kessik.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Answer 6 (new owner's call 6, 15:09 EST): the public edition gets Chat too, with two ways to plug in an agent: (a) Claude Code on the user's own Mac, in their repos, over SSH, with no server to install; and (b) a small open agent protocol, published with Kessik, so a user can connect their own home agent the way Kessik Home connects to the mini. This replaces option (a) of section 5.5 ("public edition has no Chat"). The protocol carries no data off the user's machines by design.
- The document lives in the Kessik repository at `docs/agent-protocol.md`. It is public. It names no person, no address, no host, no school, employer, client or project, and nothing from home-server's private design. Use generic names: "the agent", "the user's machine", "the agent user". `scripts/check-public.sh --wide` scans documents too; run it.
- The document states: the transport (SSH, one request per connection, the request in `SSH_ORIGINAL_COMMAND`, shaped `<verb> [<int>] [<payload>]`, the reply on standard output as one JSON object, the exit status); the verb set (a minimal required set for chat, and optional groups); the request and reply shapes; versioning and a `hello` or capability reply that lists the verbs and the protocol version, so a client can check before it enables Chat; the error shapes; size caps for payload and reply.
- Key rules (these get the Deep review): the agent's key is a dedicated key for Kessik, never the user's login key. Its `authorized_keys` line is `restrict,command="<the agent entry point>"`, so the key can run the one entry point and nothing else: no shell, no pty, no port or agent forwarding. The entry point reads only `SSH_ORIGINAL_COMMAND`, takes the verb from a fixed allow list, and never passes request text to a shell. An unknown verb is refused. A request is size capped. The agent runs as its own user with no access to the human user's home folder or the human user's terminal multiplexer.
- Approval rules: a model never approves a permission prompt. An action with a level (a job start, a send, a release) is a signed approval: the client signs with a key that lives on the client device (a tap key for the middle level, a biometric key for the highest level), and the agent checks the signature against a pinned public key list that only the human owner can change. A quick reply or a spoken answer never counts as an approval. State these as rules every agent must keep to be compatible.
- Data rules: the protocol itself sends nothing to any third party. What an agent does with a request is its own business, but a compatible agent must say, in its `hello` reply, whether it sends any content off the machine, so the client can show that line to the user. The protocol carries no cloud credentials.
- Chat verbs to document (derive the real minimal set from `cli.py` and generalize their names where the home agent's are home-specific): start or continue a conversation and send text, read a conversation, read a turn (including an activity label from a fixed set and quick-reply choices, at most four and 30 characters each), and a health line. Optional groups: jobs and approvals, channels, files. A client must work with only the required chat group.
- Style: the document follows `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. It has a short example of one request and one reply per required verb, and a conformance checklist at the end.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `docs/agent-protocol.md`

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5); Deep review of the key and forced-command rules). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the files in the read list, in order. List every verb of `cli.py` with its request and reply, and mark which ones Kessik's chat needs.
3. Decide the minimal required set for chat, and the optional groups. Write the decision at the top of your working notes, and keep home-specific verbs (mail, drafts, inbox clean-up, repos tier tables) out of the document or in a clearly optional "extensions" group named generically.
4. Write `docs/agent-protocol.md`: overview, transport, the key and forced-command rules, request grammar, reply and error shapes, the `hello` capability reply with its version, the required chat verbs with one example each, the optional groups, the approval rules, the data rules, versioning, and the conformance checklist.
5. Add a section "What a client must check before it enables Chat": the protocol version it knows, the required verbs present, and the data statement. Item 75 builds that check from this section.
6. Run `scripts/check-public.sh --wide` and fix any hit. Read the whole document once for any personal or home-specific word.
7. Ask for the independent Deep (Fable 5.2) review of the key rules, the forced-command rules and the approval rules, read only, in its own worktree. Fix its findings or record why one stands.

## Ask before building

Nothing blocks. One judgement is yours: the protocol's name and version string. Use "Kessik Agent Protocol" and version `1`, and say so in the close-out. Zach may rename it later; the name appears in one place in the document.

## Not in scope, whoever asks

- Any Swift code (items 75 and 76).
- Any change in home-server to make the home agent follow the protocol; if the home agent differs from the document, list the differences in the close-out as a possible home-server row.
- Any home-server specific verb, host, key file path or personal data in the document.
- A hosted service, an account system, or any server that Kessik would run.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
scripts/check-public.sh --wide
```
Green means the check reports no hit in `docs/agent-protocol.md`. No Xcode gate is needed because no code changes; say so in the close-out. Zach reads the document, and the Deep review's findings are in the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

**Done when:** `docs/agent-protocol.md` exists, `scripts/check-public.sh --wide` reports no hit in it, and a Deep (Fable 5.2) read-only review of the key, forced-command and approval rules is applied. **Model:** Sonnet 5.5 (builder), Fable 5.2 (review). **Branch:** row-74-build. No Xcode gate: no code changed.

**What changed.** New file `docs/agent-protocol.md`: transport, the key and forced-command rules, request grammar, reply and error shapes, size caps, the `hello` reply, the six required chat verbs (`hello`, `convs`, `conv`, `send`, `turn`, `health`) with examples, optional groups (jobs and approvals defined; channels and files reserved; `x-` extensions), approval rules and signed approval object, data rules, versioning, the client check before Chat is enabled (for item 75), and a conformance checklist. Name and version: "Kessik Agent Protocol", version 1 (title only; wire value `kessik-agent`).

**Deep review.** 23 findings (6 must fix, 13 should fix, 4 nits). All must-fix and should-fix items were applied: no other login path for the agent user, payload values never reach a shell or path, option rules after `restrict`, environment and start-file rules, strict ASCII grammar, refuse (not cut) long text, extension verbs cannot touch keys or levels, an unsigned approve proves nothing, level follows the effect, job digest in the signed target, fixed forms for kind, time and machine id, pinned machine id, nonce store rules, key list rules, config file write protection, client signs only on a touch, kind list with floors. Nits 6, 7, 23 applied. Nit 11 is a note for the reference build.

**Differences between the home agent and the document (possible home-server row).** `ping` is the home name for `hello` (and lacks `protocol`, `verbs`, `limits`, `data`). No `activity` or `choices` in `turn`. No request size cap, no payload text refusal (it cuts at 8000), `raw.split()` accepts looser whitespace than the grammar, `\d` accepts non-ASCII digits, `conv` is not paged, no `code` field, stderr is not silenced, errors repeat up to 300 characters of detail. `job-approve` is named `card-approve` there, jobs have no `digest`, and approval signing lives in the bridge, not in the verb payload.

**Invented decisions to ratify (the home agent does not yet do these).** Caps (16 384 byte request, 1 MiB reply, 200 messages per `conv`, 100 identifiers), the activity label set, the `code` list, the `digest` field, `machine_id` in `hello`.

**Still owed.** Items 75 and 76 (client and adapter). Zach reads the document.

Sign-off, 2026-12-10: builder Sonnet 5.5, Deep review Fable 5.2 (23 items; 6 must and 13 should applied, 3 of 4 nits applied), branch row-74-build, relay passes 0, fix rounds 0. Not re-reviewed after the fixes (open). Open for Zach: ratify the caps and fields the home agent does not use yet, and the name and wire value kessik-agent (open). The home agent differences from the document need a home-server row (open).
