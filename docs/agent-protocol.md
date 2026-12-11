# Kessik Agent Protocol, version 1

This document describes how Kessik talks to a home agent: a program that runs on a machine the user owns, keeps the user's chats, and answers requests over SSH. Anyone can write an agent that follows this document. A user can then connect that agent to Kessik without any server run by the Kessik authors. The protocol sends nothing to a third party. Everything it carries goes from the user's device to the user's machine and back.

The name "Kessik Agent Protocol" appears in the title of this document only. The wire value is the fixed text `kessik-agent` (see "The hello reply"), so a rename touches the title alone. Words in this document follow RFC 2119 meaning: "must" is a rule for compatibility, "should" is advice, "may" is a choice.

## Overview

The client is the Kessik app. The agent is a program on the user's machine, run by its own operating system user (called "the agent user" here). The two talk over SSH. Each request is one SSH connection that runs one command and ends. The agent answers with one JSON object on standard output.

There is no daemon protocol, no web server, no open port other than SSH, and no account system. The user's machine needs SSH login and the agent entry point, and nothing else.

A client must work with only the required chat group of verbs. Other groups are optional, and a client shows a feature of an optional group only when the agent lists the group in its `hello` reply.

## Transport

1. The client opens an SSH connection to the agent user on the user's machine, using the dedicated key described in "The key and the forced command".
2. The client sends one command string. sshd does not run that string. Because the key is forced to one entry point, sshd runs the entry point and puts the client's string in the environment variable `SSH_ORIGINAL_COMMAND`.
3. The entry point parses the string (see "Request grammar"), does the work, writes one JSON object followed by a newline to standard output, and exits.
4. The client reads the reply and closes the connection.

A client may keep one SSH connection open and send many commands over it, one command per channel. Each command is still an independent request. The agent must not keep state between requests in the SSH layer. Anything that must last (chats, turns, jobs) lives in the agent's own storage.

The client should set a timeout. Twenty seconds is a good value for every verb. A verb that starts long work (`send`) returns at once with an identifier, and the client polls (`turn`, `conv`) until the work ends.

If the login shell of the agent user prints text before the entry point runs, the reply can have extra lines in front of it. The client must read the last line of standard output that starts with `{` and ignore the rest.

## The key and the forced command

These rules get the closest review, because a mistake here gives a stolen or misused key a shell on the user's machine. An agent is compatible only when all of them hold.

**A dedicated key.** The agent has its own SSH key pair for Kessik. It is never the key the user logs in with. The private half is made on the client device and never leaves it. A user with several devices should make one key for each device, so that one device can be cut off alone. The user revokes a device by deleting its line from the agent user's `authorized_keys` file. After that the user should end the open SSH sessions of the agent user, because an open connection stays valid.

**The authorized_keys line.** The line has this exact form, with the public key last:

    restrict,command="<path of the agent entry point>" ssh-ed25519 AAAA...

The `restrict` option turns off every extra: no pty, no port forwarding, no agent forwarding, no X11 forwarding and no user rc file. The `command` option forces sshd to run the entry point for every login with this key, whatever the client asked for. The line has no option other than `restrict` and `command`, before or after them, with one exception: an option that only narrows the key (`from`, `expiry-time`) may follow. The options `pty`, `port-forwarding`, `agent-forwarding`, `X11-forwarding`, `user-rc`, `permitopen`, `permitlisten`, `tunnel` and `environment` must never appear, because an option after `restrict` turns that feature on again. Options already present on a key the user pastes in must be dropped before this line is written. A key whose line has no `restrict` and no `command` is not a Kessik agent key. The key type is `ssh-ed25519`, `ecdsa-sha2-nistp256` or a `sk-` hardware key type.

**One entry point.** The key can run the entry point and nothing else. The entry point must obey these rules:

1. It reads the request only from `SSH_ORIGINAL_COMMAND`. It reads no other environment variable, no file and no standard input as part of the request. When `SSH_ORIGINAL_COMMAND` is absent or empty, it refuses. The path in `command` is an absolute path with no space, quote or shell character, and the entry point starts its interpreter in a mode that ignores environment variables and the user site folder. The SSH server must not accept environment variables from the client for the agent user, other than locale names, and must not permit a user environment file.
2. It splits the string at single spaces. It never passes any part of the string, or any value decoded from the payload, to a shell, to `eval`, to an unsafe decoder, to a format string or to a query as text. It never uses such a value as a file path, as part of a file path, or as an argument of a program. A value that goes to a database goes as a bound parameter. A verb that must name a file takes an identifier, and the agent finds the path in its own storage.
3. It takes the verb from a fixed allow list written in the entry point itself. No file, no environment variable and no request can add a verb. An unknown verb is refused before the entry point opens any storage.
4. It checks the form of every argument (see "Request grammar") and refuses a request that does not fit. It does not try to repair a request.
5. It refuses a request longer than the cap in "Size caps" before it parses the payload.
6. It writes exactly one JSON object. A refusal is a JSON object too (see "Errors"). An uncaught fault is turned into a refusal, so the reply is always one JSON object. It writes nothing to standard error, because a fault trace can show paths to the client.

**The agent user.** The agent runs as its own operating system user. That user has no access to the human user's home folder and no access to the human user's terminal multiplexer or login sessions. The agent user's own home folder is closed to every other user (mode 0700 or stricter), so that the human user, and any program the human user starts, cannot read the agent's stored chats, facts or logs. The agent user has no other way to log in over SSH. Every line of its `authorized_keys` file has the exact form above. The agent user has no password login and no keyboard-interactive login, and the SSH server trusts no certificate authority and no key command for that user. An SSH server that lets the agent user log in by any other means is not compatible. The SSH server should list that user by name in its allow list, and should set, in a `Match User` block for that user, a forced command, no forwarding, no terminal and no password login, so that a bad `authorized_keys` line cannot widen the key.

The `authorized_keys` file, the entry point, its code and the shell start files of the agent user are owned by another user, and the agent user cannot write them. The agent user has no administrator right and cannot use `sudo`. So a program that the agent runs cannot add a key or change the door.

**The host key.** The client must check the machine's SSH host key. On first contact the client shows the user the host key fingerprint and asks the user to accept it. The client stores it and refuses the machine later if the key changes, until the user accepts the new one.

## Request grammar

A request is one line of text:

    <verb> [<int> ...] [<payload>]

- The parts are separated by single spaces. No part contains whitespace.
- The whole line matches `[a-z][a-z0-9-]{0,31}( [0-9]{1,9})*( [A-Za-z0-9_-]+)?` in ASCII. The entry point refuses any other line, including a line with a tab, a newline, a control byte, a leading or trailing space, two spaces together, or a byte above 0x7E. Digits are the ASCII digits 0 to 9 only. A payload is refused when it has a character outside the alphabet, has padding, is not valid UTF-8 after decoding, or has a repeated key.
- `<verb>` is a lowercase name: letters, digits and hyphens.
- `<int>` is a decimal number of 1 to 9 digits. It is an identifier or a count. A verb defines how many it takes.
- `<payload>` is at most one, and it is last. It is a JSON object, encoded as UTF-8 and written in base64url without padding (the alphabet `A-Z a-z 0-9 - _`). A payload that decodes to anything other than a JSON object is refused.
- Text that a user wrote, such as the body of a message, always travels inside the payload. It never appears as a bare part of the line.

Example. The request below sends the message "Hello" as the start of a new chat:

    send eyJjb252IjpudWxsLCJ0ZXh0IjoiSGVsbG8ifQ

The payload decodes to `{"conv":null,"text":"Hello"}`.

## Replies

Every reply is one JSON object on one line.

A success has `"ok": true` and the fields the verb defines:

    {"ok": true, ...}

A refusal has `"ok": false` and a message:

    {"ok": false, "error": "ValueError: unknown verb 'frob'"}

Field names are lowercase with underscores. Times are text in ISO 8601 form. A client must ignore fields it does not know, so that an agent can add fields without a new protocol version.

### Errors

The `error` field is a short text for the user or a log, at most 300 characters. It names the kind of fault and says what was wrong. It must not repeat more than 40 characters of the request, and it must not hold stored user data, paths or secrets.

An agent may add a field `code` with one of these values, and a client must work when `code` is absent:

| code | Meaning |
|---|---|
| `unknown-verb` | The verb is not on the allow list. |
| `bad-request` | The line, an argument or the payload has the wrong form. |
| `too-large` | The request is longer than the cap. |
| `not-found` | The identifier names nothing. |
| `unsupported` | The verb is on the allow list, but this agent does not do it now. |
| `approval-refused` | A signed approval is missing or does not verify. |
| `busy` | The agent cannot take the request now. The client may try again later. |
| `internal` | The agent failed. |

A client must treat an `ok` of `false`, a reply that is not a JSON object, an empty reply, and a reply that is too large, all as a refusal. It must not retry a refusal on its own, except `busy`.

### Exit status

The entry point exits with status 0 whenever it wrote a reply, including a refusal. A non-zero status means the entry point could not write a reply. A client reads the JSON object, not the status, and treats a non-zero status with no JSON object as a refusal.

## Size caps

| Item | Cap |
|---|---|
| The whole request line | 16 384 bytes |
| The `text` of a message | 8 000 characters. The agent refuses a longer text with `too-large`. |
| One reply | 1 048 576 bytes (1 MiB) |
| Quick-reply choices in one turn | 4, each at most 30 characters |
| Identifiers in one request | 100 |

An agent that needs to send more than the reply cap must page its answer. The verbs `conv` and `convs` page (see below). A client must stop reading after 1 MiB.

## The hello reply

The `hello` verb takes no arguments and writes no data to disk. It tells the client what the agent can do, so the client can check before it enables Chat.

Request:

    hello

Reply:

    {
      "ok": true,
      "protocol": "kessik-agent",
      "version": 1,
      "name": "Example agent",
      "groups": ["chat", "jobs"],
      "verbs": ["hello", "convs", "conv", "send", "turn", "health", "jobs", "job", "job-approve", "job-reject"],
      "limits": {"request": 16384, "text": 8000, "reply": 1048576},
      "data": {
        "leaves_machine": false,
        "note": "Chats stay on this machine and go only to a local model."
      }
    }

Fields:

- `protocol` is the fixed text `kessik-agent`. A reply with any other value is not from a compatible agent.
- `version` is the highest protocol version the agent speaks, a whole number. This document is version 1.
- `name` is a short text the client may show. At most 60 characters.
- `groups` lists the groups the agent implements: `chat` (required), `jobs`, `surface`, `channels`, `files`.
- `verbs` lists every verb on the agent's allow list. Each verb of a listed group must appear here. The client uses this list, not the group names alone, to decide what it can call.
- `limits` are the caps the agent enforces. They may be lower than the caps in "Size caps", never higher. A client uses the lower of its own cap and the agent's cap.
- `data` is the data statement (see "Data rules").

The verb `ping` is an older name that some agents keep. It returns at least `{"ok": true, "version": 1}`. A client speaks to a `ping` only agent as if `hello` returned that, with no verb list, and enables nothing beyond what the user turns on by hand.

## Required verbs: the chat group

An agent that lists the `chat` group implements all six verbs below: `hello` (above), `convs`, `conv`, `send`, `turn` and `health`. A conversation (called a "conv" in the verb names) is one chat thread with a numeric identifier.

### convs: list conversations

Request: `convs`

Reply:

    {"ok": true, "convs": [
      {"id": 7, "title": "Plan for Saturday", "updated_at": "2026-01-04T09:30:00-05:00", "last": "Sounds good."}
    ]}

The list holds the most recent conversations, newest first, at most 50. `last` is the text of the newest message, or null. `title` is at most 80 characters.

### conv: read a conversation

Request: `conv <id> [<after>]`

`after` is a message identifier. The agent returns only the messages whose identifier is greater than `after`. If `after` is absent it is 0. The client uses `after` to fetch only what is new. A conversation may be long, so the agent returns at most 200 messages in one reply, oldest first. If it cut the list, it adds `"more": true`, and the client asks again with the identifier of the last message it has.

Example: `conv 7 41`

Reply:

    {"ok": true,
     "messages": [
       {"id": 42, "role": "user", "text": "What is on my list today?", "created_at": "2026-01-04T09:31:00-05:00"},
       {"id": 43, "role": "assistant", "text": "Two things: the dentist at 3 and the report.", "created_at": "2026-01-04T09:31:09-05:00"}
     ],
     "turn": {"id": 12, "conv_id": 7, "status": "done", "error": null}}

`role` is `user` or `assistant`. `turn` is the newest turn of the conversation, or null. The `turn` shape is the one in the `turn` verb below. If the identifier names no conversation, the agent refuses with `not-found`.

### send: send text

Request: `send <payload>`

The payload is a JSON object with these fields:

- `conv`: the conversation identifier, or null to start a new conversation.
- `text`: the message text, at least one character after trimming.

The agent stores the message and starts a turn. It does not wait for the reply text. It returns at once.

Example payload: `{"conv": 7, "text": "Thanks. Anything else due?"}`

Reply:

    {"ok": true, "conv": 7, "turn": 13, "message": 44, "queued_behind": false}

`turn` is the identifier the client polls. `queued_behind` is true when the agent has other work first. A message that is empty after trimming is refused with `bad-request`. A quick-reply choice that the user taps travels as an ordinary `send` with the choice text. It is the user's message and nothing more (see "Approval rules").

### turn: read a turn

Request: `turn <id>`

A turn is the agent's work on one message. The client polls it until `status` is `done` or `error`. A poll every one to two seconds is enough.

Reply:

    {"ok": true, "turn": {
      "id": 13, "conv_id": 7, "status": "running", "error": null,
      "activity": "searching",
      "choices": []
    }}

- `status` is one of `queued`, `running`, `done`, `error`.
- `error` is a short text when `status` is `error`, otherwise null.
- `activity` is a label from the fixed set below, or null. It says what the agent is doing now, so the client can show one line under the message. It is never free text. A client shows its own words for each label, and ignores a label it does not know.
- `choices` is the list of quick-reply choices for the assistant's newest message: at most 4, each at most 30 characters, each a plain text with no markup. It is empty unless `status` is `done`. The client draws each choice as a button that sends the text through `send`.

The activity labels in version 1: `thinking`, `working`, `reading`, `searching`, `checking`, `saving`. An agent must not invent others. A later version may add labels.

If the identifier names no turn, the reply is `{"ok": true, "turn": null}`.

The assistant's reply text arrives as a message, read with `conv`. The turn only reports progress.

### health: a health line

Request: `health`

Reply:

    {"ok": true, "health": {"status": "ok", "detail": "Model ready", "jobs_running": 0}}

- `status` is `ok`, `degraded` or `down`.
- `detail` is a short line for the user, at most 120 characters, with no paths and no addresses.
- Other fields are allowed, and a client ignores the ones it does not know.

The client calls `health` to decide whether to show Chat as ready. A `degraded` or `down` agent still answers every other verb that it can.

## Optional groups

An agent lists an optional group in `hello` only when it implements every verb of that group.

### Group jobs: jobs and approvals

Jobs are units of work that need the user's approval before they start, such as a task for a coding assistant, a release or a message to another person. The group has these verbs:

| Verb | Request | Reply |
|---|---|---|
| `jobs` | `jobs` | `{"ok": true, "jobs": [Job, ...]}` |
| `job` | `job <id>` | `{"ok": true, "job": Job}` |
| `job-approve` | `job-approve <id> <payload>` | `{"ok": true, "job": Job}` |
| `job-reject` | `job-reject <id>` | `{"ok": true}` |

A Job is an object:

    {"id": 5, "title": "Publish the release", "kind": "release", "status": "proposed",
     "level": 3, "warnings": [], "detail": "...", "digest": "<64 hex characters>"}

A job does not change after it is proposed. A change makes a new job with a new identifier, and an identifier is never used again. `digest` is the SHA-256 of the exact action the agent will do, in lowercase hexadecimal. `status` is one of `proposed`, `approved`, `rejected`, `running`, `waiting`, `done`, `failed`. `level` is the approval level (see "Approval rules"). `warnings` are fixed short texts the agent wants the client to show above the approve button.

The payload of `job-approve` has an optional field `approval`: the signed approval object (see "Approval rules"). It is required when the job's `level` is 3 or 4. A job at level 1 or 2 needs no signature, and an unsigned `job-approve` proves nothing about who sent it (see rule 8 of "Approval rules").

### Group channels

A channel is a named place that has its own chats and its own scope for the agent, for example one for each project. The group name `channels` and a field `channel` on the `send` payload are reserved. The verbs and shapes of this group are not part of version 1, and an agent must not list `channels` in `hello` until a later version defines them.

### Group files

The group `files` carries files the user shares with the agent. It is reserved in the same way as `channels`. Version 1 defines no verbs for it.

### Group surface: app places

The client describes the places of the app once, and the agent's model may propose one place card per reply. The client draws the card from its own list and opens the place only after the user taps it. Nothing in this group changes the client or the agent's data.

| Verb | Request | Reply |
|---|---|---|
| `surface-set` | `surface-set <payload>` | `{"ok": true, "surface": "<hash>", "entries": 56}` |

The payload is `{"hash", "entries"}` and nothing else:

- `hash` is 8 to 128 lowercase hexadecimal characters. The client sends the SHA-256 of its entry list.
- `entries` is a list of 1 to 300 entries. Each entry has `id`, `kind`, `title` and `class`, and may have `summary` and `params`.
- `id` is at most 64 characters: lowercase letters and digits, with `.` or `-` between them, for example `settings.appearance`. Ids are unique.
- `kind` is `place`, `setting` or `action`. `class` is `open`, `change`, `act`, `signed` or `deny`.
- `title` (at most 60 characters) and `summary` (at most 200) are plain text on one line, from the set of ASCII letters, digits, space and `. , ' ( ) & / : ; ? ! + > -`.
- `params` maps at most 8 names to exactly one of `{"values": [...]}`, `{"entity": "job" | "chat"}` or `{"min": n, "max": n}`.

The agent checks the whole payload against these rules. A payload that breaks one is refused whole, and the stored list stays. The agent keeps only the newest list. `ping` and `send` return the stored hash as `surface` (null when none), so the client sends its list again when the hash differs from its own.

A message of `conv` may carry `surface`: `{"id", "params", "reason"}` or null. `id` is an entry of the stored list, `params` holds a value for each parameter of that entry, and `reason` is a line of at most 120 characters or null. The agent never stores a card for an entry of class `deny`. A topic that read outside text (mail, a calendar, a shared file) may propose class `open` only, and keeps no reason.

A message of `conv` and `thread`, and the turn object, carry `tainted`: true when the message's topic read outside text at any turn, also true for no topic or a gone topic. The client draws a `change` card only when `tainted` is present and false. A missing flag (an older mini) draws no `change` card. An `open` card ignores the flag.

The client checks a proposal again against its own list before it draws anything. It draws no card for an unknown id, an entry that is not available now, a class it does not draw, a `deny` entry or a bad value. A malformed `surface` field reads as no card and never fails the message. The card's title, icon and path come from the client's list, never from the model. The Kessik client sends the classes it can draw: `open`, `change` and `deny` today.

### Extensions

An agent may add verbs of its own. An extension verb must have a name that starts with `x-`, for example `x-weather`. It must be listed in `verbs` in `hello`, it follows every rule in this document, and it does not appear in `groups`. An extension verb that does an action with a floor of level 3 or 4 must take a signed approval object and check it by the rules in "The signed approval object". No verb, of any group, may read, add, change or remove a pinned key, a level, a floor, an `authorized_keys` line or the nonce store. A client that does not know an extension verb never calls it.

## Approval rules

These rules protect the user from a model that acts without permission. Every compatible agent must keep them.

1. **A model never approves.** No language model, in the agent or outside it, may approve a permission prompt or a job. Only the human user approves.
2. **Levels.** Every action that changes something outside the chat has a level from 1 to 4. Level 1: act and log. Level 2: act and tell the user afterward. Level 3: one signed tap on the client device. Level 4: a signature made with a key that needs the user's biometric check on each use. The level of an action comes from a list fixed in the agent's code. A configuration file may raise a level. It must never lower one below the fixed floor. That file is stored under the same rule as the pinned key list: no program the agent runs can write it.
3. **Floors.** Sending a message to another person, deleting data, spending money and entering a credential have a floor of level 4. Publishing a release and uploading a file have a floor of level 3. An agent may set higher floors and must not set lower ones.
4. **Signed approval.** An action at level 3 or 4 needs a signature in the request. The signature is made on the client device, with a private key that never leaves that device. The tap key signs for level 3. The biometric key signs for level 3 and 4.
5. **Pinned public keys.** The agent checks each signature against a list of pinned public keys. The list is stored where only the human owner can change it, and where no program the agent runs can write. An empty list means every signed action is refused. The list holds at most 8 keys. Each line is `<use> ecdsa-sha2-nistp256 <base64 key blob> [comment]`, where `use` is `tap` or `biometric`. A bad line or a repeated key makes the whole list invalid, and then nothing is accepted. A list that is missing or cannot be read is treated as empty. The agent checks that each key is a point on the curve. No verb and no request can change the list. The agent cannot prove that a `biometric` key needs a biometric check, so the client must make that key with a biometric check required for each use and no passcode fallback.
6. **Words are not approvals.** A quick-reply choice, a typed "yes", a spoken answer and any text from a model never count as an approval. A choice that looks like an approval is only a message.
7. **Voice never approves.** A client must not turn speech into a signature.
8. **An unsigned approve proves nothing.** Any process that runs as the agent user could run the entry point itself, so an unsigned `job-approve` could come from a model. An agent must treat it as a request that a model could have made. A job that the user must approve before it starts has level 3 or higher. A job at level 1 or 2 may start without approval, and its `job-approve` gives it no power that it did not have. No model, and no tool a model runs, may run the entry point or write the job store.
9. **The level belongs to the effect.** An approval for a job covers only the kind that was signed. When a running job reaches an action whose floor is higher than the level of its approval, the agent stops that action until it has a separate signed approval for that kind and target. The agent computes the level at the time of the check, from the kind and the fixed floors. It never takes the level from the request, from the stored job or from model text.
10. **The client signs only on a touch.** The client makes a signature only after the user touches the approve control inside the open app, while the app shows the kind in the client's own words, the level and the target of a job that it read with `job`. The client never makes a signature from a notification action, a widget, a link, a shortcut, an assistant request, an automation, a message or a quick-reply tap. The approve control looks different from a quick-reply button, and the client never builds it from message text, a `choices` entry, a `title` or a `detail`. A client refuses to sign a kind that it does not know. The agent moves a job from `proposed` to `approved` only through `job-approve`. An approval key signs only the approval text defined here, never an SSH login and never any other data.

### The kind list

Version 1 fixes these kinds and their floors. An agent may add kinds with a floor of its own and must not lower any floor below.

| Kind | Floor |
|---|---|
| `release`, `upload` | 3 |
| `send-message`, `delete`, `spend`, `fill-credential` | 4 |

### The signed approval object

The `approval` field is a JSON object with exactly these five fields:

    {"kind": "release", "target": "job-5", "nonce": "Q3x9...", "time": 1767540000, "sig": "..."}

- `kind` is one of the names in the kind list above, 1 to 40 characters from `a-z 0-9 -`. An unknown kind is refused.
- `target` is the thing the action acts on, 1 to 200 characters from `A-Z a-z 0-9 . _ : / @ + -`. For a job it is `job-<id>:<digest>`. The client reads the job with `job <id>` directly before it signs and signs the digest it received. The agent computes the digest again at the check and refuses when it differs. The agent compares `target` for equality only. It never uses it as a path, an address or an argument of a program.
- `nonce` is 16 to 64 characters from `A-Z a-z 0-9 _ -`, new for each signature.
- `time` is a JSON whole number above 0 and below 2^40, in seconds since the Unix epoch. It is not a float, a text or a true or false value. In the signed text it is written in decimal with no sign and no leading zero.
- `sig` is a 64 byte ECDSA P-256 signature (the raw form: 32 bytes r, then 32 bytes s) written in base64url without padding, 86 characters. The value of s must be in its low form (at most half the curve order), and r and s are each from 1 to the curve order minus 1. The unused bits of the last character are zero.

The signed bytes are this text, encoded as UTF-8, hashed with SHA-256 by the signature algorithm:

    kessik-approval-v1\n<machine id>\n<kind>\n<target>\n<nonce>\n<time>\n

`<machine id>` is 8 to 64 characters from `A-Z a-z 0-9 -`. It is a stable identifier of the machine the agent runs on, so a signature is good for one machine only. Each field is checked before the text is built, so no field can hold a newline. An agent that lists the `jobs` group must give `machine_id` in `hello`. The client stores it with the host key at first contact. If it changes later, or if two machines report the same value, the client refuses to sign until the user confirms. The agent reads its machine identifier from the machine itself, or from a place that no program the agent runs can write. The first line is a fixed text that no other signature of the same key can start with, so a login signature can never be read as an approval.

The agent accepts an approval only when all of these hold:

1. The `kind` and `target` are exactly the action the agent is about to do.
2. The `time` is within five minutes of the agent's own clock, and the clock has not moved back more than 60 seconds below the highest time the agent has seen.
3. The `nonce` was never used before. The agent stores used nonces, and a used nonce is refused for as long as its time could still pass the window. The agent records the nonce only after checks 1, 2 and 4 pass. The test for a used nonce and the write of the new nonce are one step under one lock, and the step ends before the action starts. A signature is used up even when the action fails later. A missing, unreadable or full store refuses every approval. The agent never makes the store again without action by the owner, and after a new store is made the agent refuses every approval for ten minutes. The highest time seen is the agent's own clock reading, kept in the same store.
4. The signature verifies against a pinned key whose use allows the level.

Any other case is refused with `approval-refused`.

## Data rules

1. The protocol itself sends nothing to any third party. It has no telemetry, no analytics and no callback.
2. The protocol carries no cloud credentials. No request or reply holds an API key, a token or a password for a service.
3. What the agent does with a message is its own business, with one duty: the `hello` reply must say whether the agent sends any content from a request, a chat or the user's data off the machine. The field is `data.leaves_machine`, a true or false value, and the field `data.note` is a short line for the user, at most 200 characters. An agent that is not sure must say true.
4. The client shows the `data.note` to the user before it enables Chat, and again in the agent's settings. The client must not hide it.
5. An agent that holds the user's mail, calendar, messages or personal facts should keep them on the machine and give them only to models that run on the machine. The protocol does not check this, so the `data` statement is the user's signal.

## Versioning

The protocol version is a whole number in the `hello` reply. A change that keeps old clients working (a new optional field, a new optional group, a new activity label) does not change the number. A change that can break an old client (a new required verb, a changed field meaning) adds one to the number. A client speaks the protocol versions it knows. A client must not enable Chat for an agent whose `version` is higher than the highest version the client knows. It tells the user to update Kessik instead. An agent may speak a lower version than the client. The client enables Chat when it knows that version.

## What a client must check before it enables Chat

A client runs these checks, in order, each time the user connects an agent, and again when the connection is made anew after a failure. It enables Chat only when every check passes.

1. **The host key.** The machine's SSH host key matches the one the user accepted.
2. **A reply.** The command `hello` returns a JSON object with `ok` true and `protocol` equal to `kessik-agent`.
3. **The version.** The reply's `version` is a version the client knows (see "Versioning").
4. **The required verbs.** The reply's `groups` has `chat`, and the reply's `verbs` has all of `hello`, `convs`, `conv`, `send`, `turn` and `health`.
5. **The limits.** The client can work with the reply's `limits`. In particular, the `reply` limit is at least 65 536 bytes.
6. **The data statement.** The reply has `data.leaves_machine` as a true or false value and `data.note` as text. The client shows the statement to the user. When `leaves_machine` is true, the client asks the user to confirm before it turns Chat on.
7. **The health line.** `health` returns `ok` true. A `down` status is shown to the user, and Chat stays off until the status changes.

When a check fails, the client tells the user which check failed in plain words and does not send chat text to the agent.

A client shows a feature of an optional group only when `groups` lists that group and `verbs` lists the verbs the feature uses. It never calls a verb that `verbs` does not list.

## Conformance checklist

An agent is compatible with version 1 when every line below is true.

Transport and key:

- [ ] The agent user has a dedicated Kessik key, not a login key.
- [ ] The `authorized_keys` line is `restrict,command="<entry point>" <key>` and has no option that widens it, before or after.
- [ ] The agent user has no other way to log in, and cannot write `authorized_keys`, the entry point or its shell start files.
- [ ] The key gives no shell, no pty and no forwarding.
- [ ] The entry point reads only `SSH_ORIGINAL_COMMAND`.
- [ ] The entry point never passes request text to a shell, to `eval` or to a path.
- [ ] The verb allow list is in the entry point and nothing can add to it.
- [ ] An unknown verb is refused before storage opens.
- [ ] A request longer than 16 384 bytes is refused.
- [ ] Every reply is one JSON object on one line, including a refusal and a fault.
- [ ] The agent runs as its own user. That user cannot read the human user's home folder or reach the human user's terminal multiplexer. The human user cannot read the agent's home folder.

Verbs:

- [ ] `hello` returns `protocol`, `version`, `groups`, `verbs`, `limits` and `data`.
- [ ] `convs`, `conv`, `send`, `turn` and `health` answer in the shapes above.
- [ ] `turn` gives an `activity` only from the fixed set and at most 4 `choices` of at most 30 characters.
- [ ] A message longer than 8 000 characters is refused with `too-large`.
- [ ] Optional verbs appear in `verbs` only when their whole group is implemented. Extension verbs start with `x-`.

Approvals:

- [ ] No model approves anything.
- [ ] A level 3 or 4 action needs a signed approval that verifies against a pinned public key.
- [ ] The pinned key list can be changed only by the human owner.
- [ ] A signed approval is checked for kind, target, time window and an unused nonce.
- [ ] A quick-reply choice, a typed word and a spoken word never count as an approval.

Data:

- [ ] The protocol sends nothing to a third party and carries no cloud credential.
- [ ] `data.leaves_machine` is true when the agent sends any content off the machine, and `data.note` says so.
