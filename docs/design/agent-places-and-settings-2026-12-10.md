# Agent places, settings and actions: scope for item 103

*Written 2026-12-10 for Kessik board item 103 (lane AW). Scope only: no code. Revised the same day after two owner directions (below).*

## 0. The ask and the answer in one page

The owner, 2026-12-10, in four messages:

1. "i also want for the agent to be able to control the settings on the phone and perform tasks if possible. like if i say show me where the help section is it proposes a card to take me to that section if possible"
2. Examples: "turn on dark mode", "show me archived chats".
3. Examples: "change x task to opus", "change x task's thinking mode", "and it proposes which mode".
4. The rule that shapes the design: the agent must not depend on code written under the hood for each new feature. It looks through what the app can do, which should be everything, and finds a way to do the thing if one exists.

**Recommendation.**

- **One description per feature, where the feature is defined.** A plain Swift registry, `AgentSurface`, built mostly from types the app already has (`ShellPlace`, `ShellSheet`, `AssistantRoute`, `Guide.all`, the `CaseIterable` setting types) through exhaustive `switch` statements. A new place, sheet, guide or setting does not compile until it has a title, a one-line summary, its parameters and a safety class. The agent side needs no change for a new feature.
- **Safety by class, not by omission.** Every entry has one of five classes: `open`, `change`, `act`, `signed`, `deny`. Security entries are in the registry with class `deny`, so the model can say "I cannot change that, here is the page", and the phone refuses a change card for them in code.
- **The phone publishes, the mini searches, the owner taps.** The phone sends the manifest to the mini when it changes (a new verb, like `repos-set`). Each turn, the mini puts a short index in the prompt (about 380 tokens today). The model reads a full entry on demand with a local tool, then proposes one card with a second tool. The phone validates the proposal against its own registry and draws the card. One tap does the thing.
- **App Intents later, as an adapter.** Apple's App Intents is a good second face of the same registry (Siri, Shortcuts), but a poor first source (section 3).
- **Jobs.** A job's model tier can change by card only while its card is still `proposed`. Thinking effort does not exist in any job spec today; adding it touches the signed start path. A running job never changes in place: the card offers a new run, which needs the normal signed approval.

## 1. What exists today (ground truth)

| Topic | What the code does today | Where |
|---|---|---|
| Tabs | Home: `chat`, `tasks`, `work`. Public: `chat`, `sessions`, `remote`. | `Kessik/App/Shell.swift`, `ShellTab` |
| Drawer places | Home: `remote`, `drafts`, `aboutMe`, `health`, `archived` (archived sessions). Public: `macs`, `archived`, `guides`. Item 95 (in flight) replaces Home's `archived` with a `sessions` place. | `ShellPlace` |
| Sheets | `sessions`, `settings`, `remote`, `connection`, `macs`, `guides`, `quickConnect`; Home adds `drafts`, `aboutMe`, `health`, `capabilities`. One router: `Shell.open(ShellDestination)`. | `ShellSheet`, `ShellDestination` |
| Chat tab stack | `AssistantRoute`: `chat`, `jobs`, `drafts`, `facts`, `deleted`. The stack is a `path` array, so a route can be pushed from code. | `Kessik/Features/Assistant/AssistantView.swift` |
| Settings pages | Macs, Appearance, Tabs, Security, About (one grouped list, item 92). The pages are plain `NavigationLink`s with no path, so code cannot open a page today. | `Kessik/Features/Settings/SettingsView.swift` |
| Guides | Five guides in `Guide.all` (`set-up`, `connect-mac`, `ssh-key`, `claude-setup`, `terminal`). Home reaches them only through Settings > About > Guides; `ShellSheet.guides` exists in both editions but is a drawer place only in the public edition. | `Kessik/Features/Guides/Guides.swift`, `Shell.swift` |
| Settings storage | `@AppStorage` with string keys in `SettingsKey`. Not an enum, so nothing lists them. | `SettingsView.swift` |
| Appearance | `SettingsKey.appearance`, `AppAppearance` = `dark`, `light`, `system`; default `dark`. Applied once at the app root with `.preferredColorScheme(appearance.colorScheme)`; `system` gives nil, so the app follows the phone. The other `.preferredColorScheme(.dark)` calls are in previews only. | `Kessik/Theme/Theme.swift`, `Kessik/App/KessikApp.swift` |
| Archived chats | Kessik Home has no chat archive. A deleted chat goes to "Recently deleted" (kept on the Mac 30 days; verbs `deleted-convs`, `restore-conv`). "Archived" exists only for jobs (`archived-jobs`) and for terminal sessions (inside the Sessions sheet). | `DeletedChatsView.swift`, `JobsView.swift` |
| Precedent | Home-server item 187: the model ends a reply with `View: jobs` (one of four fixed names); the mini stores only the name; the phone fetches the data. | home-server `agent/assistant/brain.py` |
| Model tools | The local model already calls tools. Each tool is classified for taint (`TAINT_BY_TOOL` or `NO_TAINT`), and `locked(taint)` removes tools from a tainted topic. `jobs_status` is a no-taint tool. | home-server `brain.py` |
| Card actions | Item 98 built `ChatCardActions` (primary, optional secondary, passed rule, running, done, failed, retry). No card uses it yet. | `ChatCardView.swift` |
| Job model | A proposed card (`handoffs`) stores a tier (`Deep`, `Default`, `Mechanical`, `Light`), mapped to `fable`, `opus`, `sonnet`, `haiku` in `agent/config.json`. `card-approve` accepts an edit of the tier while the card is `proposed`. After start, the model is in the `claude --model` argument of the tmux launch and in the signed start body. | home-server `agent/assistant/jobs.py`, `bridge/start.py`; Kessik `JobStart.swift` |
| Job effort | Not stored anywhere. The installed Claude Code CLI has `--effort <level>` with `low`, `medium`, `high`, `xhigh`, `max`. | `claude --help` on the Mac |

App Intents names below were checked against the iOS 27.2 SDK interface on this Mac (`AppIntent`, `AppEntity`, `AppEnum`, `EntityQuery`, `OpenIntent`, `SetValueIntent`, `UndoableIntent`, `AppShortcutsProvider`, `IntentAuthenticationPolicy` are all present). No live documentation tool was available in this session.

## 2. The design

### 2.1 One description: the `AgentSurface` registry

Each entry has: `id` (stable, dotted, lower case), `kind` (`place`, `setting`, `action`), `title` and `summary` (fixed app strings), `params` (each with its allowed values or an entity type), `class`, and two closures on the phone: `isAvailable` (edition and switches) and `perform`.

Where entries come from, so that no one writes a list by hand:

| Source type | How the entry is made | A new case without an entry |
|---|---|---|
| `ShellTab`, `ShellPlace`, `ShellSheet` | An `agentEntry` property with an exhaustive `switch` | Does not compile |
| `AssistantRoute`, a new `SettingsPage` enum | Same | Does not compile |
| `Guide.all` | One entry per guide, from `id` and `title` | Automatic |
| Settings | `SettingsKey` becomes `enum AppSetting: String, CaseIterable`; each case states its value type and class in one exhaustive `switch`. Allowed values come from the value type (`AppAppearance.allCases`, `CursorShape.allCases`, the built-in `TerminalPalette`s, a range for text size). | Does not compile |
| Actions on mini objects (jobs, chats) | An `AgentAction` enum, one case per verb that the registry offers; the parameter is an entity (`job`, `chat`) that the mini resolves from its own tables | Does not compile |

A test lists every `deny` id that must exist (section 4.4) and fails if one is missing or has another class, so a refactor cannot move a security entry out of `deny` without a test change that a reviewer sees.

### 2.2 Safety classes

| Class | What one owner tap does | Tainted topic may propose it | Examples |
|---|---|---|---|
| `open` | Opens a place. Changes nothing. | Yes (it carries no data) | Appearance page, Recently deleted, Guides |
| `change` | Sets one phone setting. The card shows the old and the new value and offers Undo. | No (recommended, question 2) | Theme, haptics, cursor |
| `act` | Runs one reversible verb on the mini. Undo where the verb has a pair. | No | Edit a proposed job's tier or effort, archive a job, restore a chat |
| `signed` | Never one tap. The card only opens the existing proposal and signed approval flow. | No | A new run of a started job on another model |
| `deny` | Nothing. The phone draws no button; the card, if any, says the change is the owner's, in Settings, and offers the page with class `open`. | Not applicable | Face ID, keys, passwords, Macs, permissions |

The class is enforced twice: the mini refuses a proposal whose class the topic may not use, and the phone refuses to draw an action for `deny` or for a class that does not match the entry in its own registry. The phone's check is the one that counts.

### 2.3 How the mini learns the surface

- **Manifest by change, not by turn.** The phone sends the manifest with a new verb `surface-set` when its hash changes (on launch, after an edition or switch change). The mini stores the newest one. Each `send` carries only the hash; a mismatch makes the phone send the manifest again first.
- **Two-step lookup.** Each turn, the mini adds the index to the system prompt: one line per available entry, `id (class) Title`, with `open` left unmarked. The model calls `app_lookup(id)` for the full entry (summary, params, allowed values). Then it calls `propose_app_card(id, params, reason)`.
- **Why tools and not a `Place:` line.** Item 187's line carries one name. Here a proposal has parameters and a reason, and the lookup is a tool anyway. A tool call gives typed arguments that the mini validates against the stored manifest. Both tools are `NO_TAINT` (the manifest is app text, not outside text). `locked(taint)` keeps `propose_app_card` in a tainted topic, but the tool then accepts class `open` only.
- **What is stored.** The assistant message gets one field, `surface`: `{"id", "params", "reason"}`, or null. An unknown id, an unknown value, a disallowed class or a `deny` id stores null. A reason is kept only in an untainted topic, at most 120 characters, shown as one muted line. `conv` and `turn` return `surface` per message, as item 187 returns `view`.
- **Current values never go to the mini.** The phone reads the old value at render time.

### 2.4 The cards (on item 98's machinery)

- **Place card** (`open`): icon and title from the phone's registry (never model text), a muted line with the path ("Settings > Appearance"), one primary button "Open". Tap: `AgentRouter.open(id)`, which closes the drawer and any sheet, switches the tab, and pushes the route. A passed card keeps its button.
- **Setting card** (`change`): title, "Dark mode: System > Dark" as old and new, primary "Change", secondary "Not now". Tap: the registry setter writes the value; done state "Theme is Dark" with an "Undo" button that writes the old value once. If the value already matches: "Theme is already Dark" and an "Open Appearance" link, no Change button.
- **Action card** (`act`): the object's name from the phone's own read (the job's repo and number from `jobs`, never model text), old and new values, the reason line, primary with the verb name ("Use opus"), secondary "Not now". Failure uses item 98's plain line and Try again.
- **Signed route card** (`signed`): one button that opens the existing proposal flow. The approval is the normal signed tap.
- **Unknown or unavailable id**: no card. The reply text shows alone.

## 3. App Intents or a plain Swift registry

| Point | App Intents as the source | Swift registry as the source |
|---|---|---|
| Typed parameters and allowed values | Yes (`AppEnum`, `AppEntity`, `EntityQuery`) | Yes, from `CaseIterable` types and entity enums |
| A new feature reaches the agent with no agent-side change | Only if the phone can list every intent. There is no public runtime API for that; the build writes the metadata into the bundle in an undocumented format, or a hand list of intent types is needed. | Yes. Exhaustive switches over existing enums force an entry. |
| Siri, Shortcuts, Spotlight | Free | Through an adapter (one generic intent per class) |
| Safety | Every intent is also reachable from Siri and Shortcuts. A `deny` entry must never be an intent, so the class still lives elsewhere. | The class lives in the entry and is checked in one place |
| Static metadata | `AppEnum` cases and their names are extracted at build time, so values cannot come from data at run time | Values can come from data (built-in palettes, guides) |
| Cost | A type per intent and per enum; build-time extraction | One entry per type case |

**Recommendation: the Swift registry is the one description.** A later, optional row adds an App Intents adapter on top: one `OpenIntent` whose parameter is a `PlaceEntity` with an `EntityQuery` that reads the registry, and one set-value intent for class `change`. Classes `act`, `signed` and `deny` are never intents. This gives Siri and Shortcuts with no second list.

## 4. The surface today (Kessik Home)

"Owner rows" are the board rows that name the file that defines the entry. A row in flight or open on that file is a file lock for the build rows.

### 4.1 Places (class `open`)

| id | Title | Path the card shows | Source and file | Owner rows |
|---|---|---|---|---|
| `chat`, `chat.new` | Chat, New chat | Chat | `ShellTab`, `AssistantRoute.chat` in `AssistantView.swift` | 63, 90, 101 (open) |
| `chat.deleted` | Recently deleted | Chat > Recently deleted | `AssistantRoute.deleted` | 63, 90, 101 |
| `tasks`, `work` | Tasks, Work | tab | `ShellTab` in `Shell.swift` | 95 (in flight), 66, 67 |
| `jobs.archived` | Archived jobs | Work > Archived jobs | `JobsView.swift` | 67, 90 |
| `drafts`, `about-me`, `health` | Drafts, About me, Health | drawer | `ShellPlace` | 95, 63 |
| `remote` | Remote | drawer (only while the Remote tab switch is on) | `ShellPlace` | 95 |
| `sessions` | Sessions (archived sessions inside) | drawer after item 95 | `ShellPlace` | 95 |
| `connection`, `capabilities` | Connection, What the assistant can do | top bar | `ShellSheet` | 95 |
| `settings` and `settings.macs`, `.appearance`, `.keybar`, `.snippets`, `.tabs`, `.security`, `.about`, `.changelog` | Settings pages | Settings > page | new `SettingsPage` enum in `SettingsView.swift` | 101 (open) |
| `guides` | Guides (the help section) | Settings > About > Guides | `ShellSheet.guides` | 24, 101 |
| `guide.<id>` (5) | Each guide | Guides > title | `Guide.all` | 24, 101 |
| `setup.remote`, `setup.assistant`, `setup.tailscale` | Setup flows | Settings > Tabs | `TabSetup` | 101 |
| `job.terminal` (param `job`) | A job's terminal | Work > job > Open the terminal | item 95's link | 95 |

`settings.security` is a place: opening it changes nothing, and every control on it keeps its own Face ID check (question 6).

### 4.2 Settings (class `change`)

| id | Title | Allowed values (from the type) | Storage | Owner rows |
|---|---|---|---|---|
| `appearance` | Theme | `dark`, `light`, `system` | `SettingsKey.appearance` | 92 (done), 101 |
| `haptics` | Haptics | `on`, `off` | `hapticsEnabled` | 92, 101 |
| `terminal.colors` | Terminal colors | built-in palettes: `default`, `solarized-dark`, `solarized-light`, `gruvbox-dark`, `tokyo-night` (imported palettes have owner-typed names, so they stay out) | `terminalPalette` | 14 (Theme) |
| `cursor` | Cursor | `block`, `bar`, `underline` | `cursorShape` | 14 |
| `cursor.blink` | Blink cursor | `on`, `off` | `cursorBlink` | 14 |
| `text.size` | Text size | 9 to 24 | `terminalFontSize` | 92 |
| `font` | Font | built-in fonts only | `monoFont` | 14 |
| `tab.remote` | Remote tab | `on`, `off` | `remoteEnabled` | 25 |

### 4.3 Actions (class `act` or `signed`)

| id | What it does | Params | Class | Verb |
|---|---|---|---|---|
| `job.model` | Change a proposed job's tier | `job`, `tier` (`Light` haiku, `Mechanical` sonnet, `Default` opus, `Deep` fable) | `act` while `proposed`; `signed` (new run) after | new `card-edit` |
| `job.effort` | Change a proposed job's thinking effort | `job`, `effort` (`low` to `max`, or default) | same | new `card-edit` |
| `job.archive`, `job.restore` | Archive or restore a job | `job` | `act` (undo is the pair) | `job-archive`, `job-restore` |
| `chat.restore` | Restore a deleted chat | `chat` | `act` | `restore-conv` |

### 4.4 Deny list (class `deny`, in the registry, never actionable)

| id | What | Why |
|---|---|---|
| `security.face-id` | Require Face ID to log in | Login security |
| `security.ssh-key` | Make, replace or delete the device SSH key | Login key |
| `security.passwords` | Save or forget passwords | Credentials |
| `macs.edit`, `macs.active`, `macs.jump-host` | Add, edit, remove or switch a Mac; jump hosts | Changes where keys and commands go |
| `assistant.user` | The Mac user of the assistant key | Changes which account the forced key reaches |
| `assistant.tab` | Turn the assistant off | The chat that proposes it would close; the owner does it in Settings |
| `capabilities.toggle` | Turn an assistant part on or off (`proactive-set`) | Permissions |
| `approval.level`, `approval.key`, `approval.pin` | Approval levels, approval keys and their pins, Face ID before a level 3 signature | Approvals (items 56, 102) |
| `breaker` | The breaker | Safety stop |
| `privacy.taint`, `privacy.sender-notes` | Taint and privacy settings, sender notes | Privacy |
| `job.approve`, `job.start`, `draft.send`, `chat.purge`, `fact.delete`, `fact.add`, `session.type` | Approve or start a job, send mail, purge a chat, change facts, type into a terminal | Sends, spends, approves or deletes |
| `notifications.permission` | System notification permission | System setting |

## 5. Worked examples

| Owner says | Model does | Card | One tap does |
|---|---|---|---|
| "show me where the help section is" | Index has `guides` ("help: how-to guides"). `propose_app_card("guides")`. Reply: "Help is in Guides, under Settings > About." | Place card "Guides", path "Settings > About > Guides", Open | Opens the Guides sheet |
| "turn on dark mode" | Index has `appearance`. `app_lookup` gives `dark`, `light`, `system`. `propose_app_card("appearance", {"value": "dark"})`. | Setting card "Theme: Light > Dark", Change and Not now. If the value is already `dark` (the default): "Theme is already Dark" with Open Appearance. If it is `system`: "System > Dark", line "System follows the phone; Dark stays dark." | Writes `dark`; the root applies it at once; Undo writes the old value |
| "show me archived chats" | No chat archive in the index; `chat.deleted` says "chats have no archive". Reply: "Chats are not archived. Deleted chats stay in Recently deleted for 30 days." `propose_app_card("chat.deleted")`. | Place card "Recently deleted", path "Chat > Recently deleted" | Switches to Chat, closes any sheet, pushes Recently deleted |
| "change the docs task to opus" | `jobs_status` finds job 12 (proposed, Mechanical). `app_lookup("job.model")`. `propose_app_card("job.model", {"job": 12, "tier": "Default"}, "the task changes a shared module")`. | Action card "Job 12, repo name: Mechanical (sonnet) > Default (opus)", reason line, "Use opus" and Not now | `card-edit` sets the tier; the card stays `proposed`; approval is still the normal signed tap. If job 12 already started: a signed route card, "Job 12 runs on sonnet. Start a new run on opus?", which opens the proposal flow |
| "change the docs task's thinking mode" | Same lookup. The model picks a value with a reason: `{"job": 12, "effort": "high"}`, "the task needs a design choice". | Action card "Job 12 thinking effort: default > high", reason, "Use high" | Same as above, after the effort rows land. Before then the entry is not in the manifest, so no card shows |

## 6. Prompt-token cost

Measured on a draft manifest of 52 entries (32 `open`, 8 `change`, 5 `act`, 7 `deny`), characters divided by 4. The full deny list in section 4.4 adds about 15 short index lines, about 100 tokens more:

| What goes in each prompt | Characters | Tokens |
|---|---|---|
| Full manifest, compact JSON | 6,172 | about 1,540 |
| Index, `id (class) Title`, one line each | 1,514 | about 380 |
| Ids only | 652 | about 160 |
| One full entry from `app_lookup` | 118 average, 217 largest | about 30, at most 55 |

At 200 entries the full manifest is about 5,900 tokens and the index about 1,450. **Recommendation: the index each turn and `app_lookup` on demand, from the start**, because the surface grows with every feature by design. Ids alone are too thin: "help" maps to `guides` only through its title. A lookup costs one extra tool step inside the existing `max_tool_iterations` of 8. The manifest itself crosses the wire only when its hash changes.

## 7. "Perform tasks if possible"

May follow this pattern (closed id, owner tap): open any place; change a `change` setting; start a new chat; open a job's terminal (open only, no typing); archive or restore a job; restore a deleted chat; edit a proposed job's tier or effort; later, mark a draft good or bad (`draft-mark`) and run the digest, each as `act`.

Must not, whoever asks: approve or reject a card; start a job in one tap; send mail or a message; spend money; delete or purge anything that has no undo; add, edit or delete facts; type into a terminal session or answer its prompt; change Macs, keys, passwords, Face ID, approval levels, permissions, the breaker or taint rules; turn the assistant off; change a board row's model column (that is a commit to a repository, not an app action).

## 8. Rows to write

The board runner writes these. Numbers are the next free ones on each board.

| Row | Title | Tier | Files | Waits |
|---|---|---|---|---|
| HS-A (home-server) | Store the phone's app manifest and let the model propose one app card | Default (Opus 5.5) | `agent/assistant/store.py`, `brain.py`, `cli.py`, `eval/assistant_selftest.py` | 187 (done) |
| K-A (Kessik) | Describe the app once: the agent surface registry, the router and place cards | Default (Opus 5.5) | new `Kessik/App/AgentSurface.swift`, new `Kessik/App/AgentRouter.swift`, `Kessik/App/Shell.swift`, `Kessik/Features/Settings/SettingsView.swift` (a `SettingsPage` path; `SettingsKey` to `AppSetting`), `Kessik/Features/Assistant/AssistantView.swift`, new `Kessik/Features/Assistant/AppCardView.swift`, `ChatView.swift`, `AssistantModels.swift` (`surface`, `surface-set`), `docs/agent-protocol.md`, new `KessikTests/AgentSurfaceTests.swift` | HS-A; 95 (holds `Shell.swift`, adds the Sessions place); file locks with 63 and 101 |
| K-B (Kessik) | Change a setting by card, with Undo | Mechanical (Sonnet 5.5) | `AppCardView.swift`, `ChatCardView.swift` (an Undo in the done state of item 98's bar), `KessikTests/AgentSurfaceTests.swift` | K-A |
| HS-B (home-server) | Edit a proposed job's tier and effort, and pass effort to the job start | Default (Opus 5.5); Deep review of `bridge/start.py` | `agent/assistant/store.py` (`handoffs.effort`), `jobs.py` (`card-edit`, spec), `cli.py`, `bridge/start.py` (optional `effort` in the allowed set, in the signed body and as `--effort`), tests | HS-A; home-server 199 and Kessik 102 (approval path) |
| K-C (Kessik) | Job tier and effort cards, and effort in the job start | Default (Opus 5.5) | `JobStart.swift` (effort allowlist and argument), `AppCardView.swift`, `AssistantModels.swift`, the approval sheet, tests | HS-B, K-B, 102 |
| K-D (Kessik, optional) | Expose places and settings to Siri and Shortcuts through App Intents | Mechanical (Sonnet 5.5) | new `Kessik/App/AgentIntents.swift`, `project.yml` | K-B; file lock with 40 on `project.yml`; question 1 |

On the waits the brief named: **item 40** (deep links) is not a wait. The place card routes inside the app through `AgentRouter`; item 40's `kessik://` links can resolve through the same router, so the second of the two to land adapts. **Item 65** (first actionable card) is not a wait either: K-B can be the first card to wire item 98's bar, and 65 reuses it. Both are file locks only (`ChatView.swift`, `AssistantModels.swift`).

## 9. Questions for the owner

1. **Siri and Shortcuts.** Add the App Intents adapter (row K-D) for `open` and `change` entries? Recommendation: yes, after K-B; never for `act`, `signed` or `deny`.
2. **Tainted topics.** A topic that read mail, a calendar or a file may propose place cards. May it propose setting or action cards? Recommendation: no. A sender must not be able to steer a change, even a small one.
3. **A running job and a new model.** "Change job 12 to opus" after it started: recommendation: no change in place; the card offers a new run, which needs the normal signed approval. Typing `/model` into the job's terminal stays denied.
4. **Effort when not set.** Recommendation: leave it unset, so Claude Code uses its own default, and show "default" on the card.
5. **Archived chats.** Kessik Home deletes chats to Recently deleted (30 days) and has no chat archive. Recommendation: keep it so; the agent maps "archived chats" to Recently deleted and says so.
6. **Security page as a place.** Recommendation: yes. Opening it changes nothing, and each control there keeps its own check.
7. **The Remote tab switch.** Recommendation: class `change`. The Assistant switch stays `deny`.
8. **The reason line.** Show the model's one-line reason (at most 120 characters, untainted topics only) on setting and action cards? Recommendation: yes; the owner asked for the model to propose a value, and the reason is what makes the tap informed.
9. **Waits.** Recommendation: build K-A without waiting on items 40 and 65 (file locks only), as section 8 says.

### Answers, 2026-12-10

The owner answered each question in chat on 2026-12-10.

1. Siri and Shortcuts: yes, later (row K-D), open and change entries only.
2. Tainted topics: place cards only.
3. A running job: the owner rejected the recommendation. A running job can change its model and thinking level in flight, the way the owner runs `/model` in their own session. The form: a fixed bridge command sends only an allowed `/model <id>` (or the level command that Claude Code accepts) into that job's session, after the owner's tap. The agent never types any other text into a job's terminal. A tap is enough; no Face ID. This is home-server item 202 and Kessik item 107.
4. Effort: always set. The agent proposes a level per task with its reason; with none, medium.
5. Archived chats: map to Recently deleted.
6. The Security page: may be opened, never changed.
7. Remote tab switch: class change. The Assistant switch stays deny.
8. The reason line: yes.
9. K-A does not wait on items 40 and 65.

Rows written: home-server 200 (HS-A), 201 (HS-B), 202 (live change); Kessik 105 (K-A), 106 (K-B), 107 (K-C), 108 (K-D).
