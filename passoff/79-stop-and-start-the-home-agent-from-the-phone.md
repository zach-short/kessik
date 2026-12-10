# 79. Stop and start the home agent from the phone

*Opened 2026-12-10, from the owner's request. The server side and its scope are home-server item 188.*

**Model: Default (Opus 5.5). Lane AB. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 188.**

This item is a placeholder until item 188's scope (`/Users/zachshort/Developer/home-server/docs/incomplete/agent-stop-start/SCOPE.md`) is answered. Then the board session rewrites this file as a full prompt: a clean Pause and Resume (and Stop and Start, if the scope keeps them) on the capabilities page and in the agent icon's menu, with a clear state, a confirm for Stop, Face ID and a signed tap for Resume, and the agent icon mood showing the state. Do not build from this file as it stands.

## Added from the reference observation, 2026-12-10

Input for the rewrite of this file, from `docs/design/reference-observation-2026-12-10.md`: the reference app has a "turn off" setting with one plain sentence under it. When this row is written in full: the paused state shows in the agent mark and in the composer placeholder ("Paused. Resume to send."), a message typed while paused waits in the queue of row 48, and only Stop has a confirm; Pause and Resume are quiet, with a check on success and an inline error with "Try again" on failure.

## Added from the item 188 scope, 2026-12-10

Home-server item 188 is scoped (`/Users/zachshort/Developer/home-server/docs/incomplete/agent-stop-start/SCOPE.md`). The owner took every recommendation: Pause stops new mail runs and replies, and the models sleep when idle; an automatic breaker trip also pauses; Resume is signed with the Face ID key; a code job card can still be approved while paused, with "The assistant is paused" on it; the line under the Pause row is "Pause stops new mail runs and replies. Jobs you started keep running." This item now waits on home-server item 194 (the bridge and agent side). Before this item is built, the board session rewrites it as a full prompt from the scope (sections 3 and 7): the phone merges the bridge and agent replies into one state (running, pausing, paused, starting, unknown).
