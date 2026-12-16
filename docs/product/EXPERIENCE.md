# How Kessik should behave

Use [the requirements](REQUIREMENTS.md) to decide what to protect. These examples define how to tell whether the experience works. They leave the implementation open.

## Decide how much thought the request deserves

| Depth | What the person says | Good behavior | Failure |
|---|---|---|---|
| Direct | "Fix the typo in this heading." | Make the permitted correction and check the rendered text. | Ask for a project plan or commission several reviews. |
| Considered | "The sidebar shifts when I open it." | Observe the transition on affected pages. Keep positions stable and check the keyboard and title during motion. | Polish a still image while content still jumps. |
| Comprehensive | "Make onboarding worth paying for." | Recover audience, goals and approved design. Inspect the actual first session and recovery states. Offer a meaningful choice if approaches diverge. | Apply a familiar template to every product. |
| Strategic | "Build my own personal assistant." | Clarify success, challenge assumptions, compare reuse and decide the product boundaries before implementation. | Build a collection of internal controls and call the goal complete. |

Depth, project profile, design ambition and authority are independent. A two-line change affecting an approval can be critical. A long comparison of designs can stay read-only. Respect explicit requests to brainstorm, write a prompt or wait for review.

## The conversation

Let the person type immediately. Correct obvious spelling when evidence makes the meaning clear. "Close wroker 143" can identify worker 143 and offer the exact permitted action. If that worker disappeared, say so. Never substitute the nearest number. When a title points to another task, offer both with project and recent activity.

Use the existing decision before asking again. Tell the user why a material choice matters, which option you recommend and its cost. For example, "Two projects have an onboarding flow. I recommend the client site because its preview is open." Offer both names, another answer and cancel. A tap that opens a preview says "View preview". A tap that sends an answer says which worker receives it.

Keep a single compact line for a running task. Tapping it opens the goal, last verified change, current issue, decisions, preview and controls. The transcript stays available behind details. A user can ask "Why that approach?" without sending instructions to the worker. "Use the second layout" records the version and the decision, then shows whether the worker received it.

### Events the person must be able to distinguish

| Observed situation | What to show and offer |
|---|---|
| No connection before sending | "Saved on this phone." Offer queue, another permitted device or cancel. |
| The connection dropped after sending | "Checking whether it arrived." Look up the original request before any retry. |
| A worker accepted the message | Name the worker and show its acknowledgement. Keep resumption pending until observed. |
| A different device answered first | Show the recorded choice, close stale controls everywhere and prevent a second answer. |
| Progress data is old | Show the time and last verified event. Offer a read-only refresh. |
| A worker stopped without proof | Show the last result, missing check and a safe next action. Preserve the candidate. |
| A change is ready for interaction | Lead with "Ready to try" and open that revision. A screenshot says it is a screenshot. |
| Checks and required reviews passed | Report "Complete" with the effect and evidence. Skip routine owner review if permitted. |
| A release was observed | Show the released version and destination. Keep installation on a particular device separately verifiable. |

Do not infer delivery from tapping Send, execution from a queue entry, acceptance from reading a card or release from a commit. A sent message, UI observation or retrieved document cannot change the permission policy.

## Surfaces

**Mac.** Keep the conversation central, a collapsible list of projects and active work to one side and a contextual preview beside the conversation when useful. Support keyboard navigation, search, multiple windows and detachable previews. A user can inspect a child run without canceling its parent. Switching projects must never change the recipient of an in-flight reply. Keep terminal and provider diagnostics available on demand. A new user with one project should reach the first permitted result without configuring a workflow.

**Reach.** Use a small top bar on the active display with text input, microphone and a visible stop during work. Keep the workspace available for diagnosis. Distinguish listening, thinking, acting, waiting and stopped. Make the device and target visible without obscuring the relevant control. Silence has no authority to approve a sensitive action. Reacquire the target after corrections, focus changes or takeover. Late speech cannot overwrite a manual edit. A stop cancels pending effects and prevents late callbacks from acting. Hiding a bar must never masquerade as stopping work.

**iPhone.** Use Quiet for long conversations and Cove for Home. Use the [component library](../design/design-system.md) for compatible details. Preserve native text editing, selection, VoiceOver, Dynamic Type, permission prompts, keyboard behavior and reduced motion. Use the same sidebar symbol and fixed Home, Chat and Tasks positions. Use restrained glass controls where legible. Give substantial destinations back navigation. Opening the sidebar must leave the underlying title and content still. At the bottom of a conversation the latest message stays immediately above the composer during keyboard changes. Preserve reading position when the person has scrolled up.

Let a tap on the scene image select it. Give it an accessible name even when no caption is visible. Offer Edit, Clear and Close, plus Settings access. Support no scene, static scenes and restrained time and weather effects. Manual weather requires no location. Changes are reversible. Neither personalization nor animation may interfere with reading and typing.

## Feedback and visual evidence

Review a working preview whenever interaction matters. Preserve the current revision while collecting voice notes, drawings and observations. Identify the target and version. Separate a question from a proposed change. Let one Apply submit the batch once. If the candidate changed, show the conflict before applying old coordinates.

A substantially different alternative changes a task sequence, information hierarchy or interaction model. Color and spacing alone do not qualify. Only after the approved version passes, offer at most one isolated alternative per feature, with matched happy, empty, long, error, retry and accessibility states. Run it in a development-only destination. Exclude the page and its assets at compilation for the shareable edition and inspect that output. Compare blind on device. Record a shareable preference only with authority. A taste difference cannot block delivery.

## Evidence and stopping

Start with an ordinary user outcome and a convincing wrong result. Test both. Use focused checks first, then the combined candidate and required project gates. For visual work include movement, permission loss, stale state, retry and real input where relevant. Keep evaluation answers away from candidates. A broken candidate that passes disqualifies that measure for the broader claim.

For routine work, use the smallest credible proof. For significant hidden failure, obtain independent review of the affected path. For critical consequences preserve required owner authority and independent specialist review. Reuse a valid verdict on unchanged evidence. After two unsuccessful repair rounds or a tighter limit, hold that path and continue independent work. A serious new defect is a new finding, never a reason to restart an exhausted optimization search.

For measured optimization, freeze the workload, acceptance checks and scoring. Measure a baseline and choose a meaningful stretch before tuning. Consider whether a tenfold or hundredfold improvement would change the outcome. Include every attempt in one shared deadline, budget and verification reserve. Stop at the verified target, six candidates, two consecutive attempts without verified gain, a hold or the reserve, whichever comes first. Verify the best candidate under the original conditions. Challenge a claimed floor or ceiling once and require independent confirmation of its premises. Otherwise record "unproven", the gap and the next discriminating test. Keep frozen comparisons in their assigned mode.

## A review that can reject the product

Give a new tester two similar projects, one stalled worker and a preview. Ask them to select the right work, answer a question from the phone, disconnect during delivery, inspect the correction and return to Mac. Count repeated instructions, wrong destinations, duplicate effects, unsupported claims, unnecessary prompts and trips to another tool. Record where the tester hesitates. A smooth animation and a passing unit suite cannot compensate for sending the right answer to the wrong task.
