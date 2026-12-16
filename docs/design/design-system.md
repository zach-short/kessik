# Kessik design system

The [experience standards](../product/EXPERIENCE.md) set the direction as of 2026-12-16. The target uses fixed bottom destinations on iPhone. Keep the current controls until an authorized change proves the transition.

Quiet is the default for the main conversation in Kessik Home. Home, Chat and Tasks
share their navigation. The conversation components cover task links, task messages
and the composer. Migrate other pages when their interaction changes. Keep the public terminal app
independent of the Home assistant.

## Who draws each control

Use the platform control when a person brings habits or permissions to it. Give it
Kessik styling when the surrounding page needs a different hierarchy. Use a custom
view when the user needs information or an action that belongs to Kessik.

| Ownership | Component | Rule |
| --- | --- | --- |
| System only | Face ID, privacy prompts, credentials, permission alerts | Present the system prompt. Explain why before invoking it. Never draw a substitute. |
| System only | Keyboard, dictation, text selection, edit menu, paste, AutoFill | Use the system editor. Preserve cursor movement, autocorrection, keyboard shortcuts and text size. |
| System only | Share, file and photo selection, dates and times | Use native pickers and share UI. Return to the same draft on cancel. |
| System only | Back gesture, focus, VoiceOver, confirmation dialogs, context menus | Use navigation and accessibility APIs. Keep critical actions available without a long press. |
| System control in a Kessik layout | Settings, search, forms and filters | Put Toggle, Picker, TextField and search in a CalmRow or page header. Keep the system control visible. Use one surrounding surface. |
| System control in a Kessik layout | Navigation and sheets | Use a stack with a back button for reading, editing or scrolling. Use a sheet for a brief choice. Keep system dismissal and respect unsaved changes. |
| System control in a Kessik layout | Messages and actions | PillComposer owns the field surround. The TextField owns editing. Button owns activation, Menu owns choices and ProgressView owns a wait with no known total. |
| Kessik | Chat transcript, task links and questions | Bubble, ChatReplies and TaskLineList own the hierarchy. Leave answers on the page. Make the full row tappable. Keep the real approval and reply checks. |
| Kessik | Home, project identity and navigation | TideHome, ChatDrawer and AgentMark give projects a recognizable identity. Keep scenery on Home. The drawer moves over a stable page. |
| Kessik | App feedback | CalmState and Notice explain empty or failed reads. Toast offers brief confirmation or Undo. A transient banner cannot be the only place to answer a question. |
| Platform-specific | Terminal, remote control and future Mac windows | Keep terminal selection, keys and scroll behavior intact. On Mac use native window controls, sidebar, commands and keyboard focus. Share task meanings and type roles. |

If a native picker looks out of place, check the enclosing row first. A menu in a
padded row already has a surface. Remove the extra capsule or border around the menu.
Reserve an opaque page for a long decision. A button that changes another person's
data must say what it does.

## Shared measurements and roles

Use [Theme.swift](../../Kessik/Theme/Theme.swift) and the existing components as
the source of values. The following measurements are in points at default text size.

| Role | Standard |
| --- | --- |
| Reading | System body 17. Use selectable text for answers. Use the chosen mono face for paths and code. |
| Identity | Use the selected mark in Chat. Give VoiceOver the name and connection state. Use serif type for the Home greeting and Outfit for ordinary page headings. |
| Action and context | System subheadline 15 medium for the action. Footnote 13 for project, state and time. Keep essential information visible at larger sizes. |
| Page rhythm | Theme.Space gives 4, 8, 12, 16 and 24. Use 16 at a normal page edge. The transcript uses 20, with 18 before a reply and 26 between turns. |
| Messages | The owner's neutral bubble has 15 horizontal and 11 vertical padding, radius 20 and a 6 point trailing corner. Keep the answer unboxed. Relax the indent for accessibility sizes. |
| Controls | At least 44 by 44 for icon controls. The composer starts at 58, grows to six lines and then scrolls internally. The send target stays in the bottom corner. |
| Color | Use adaptive background, text, surface and stroke roles. Use the profile accent for identity and actions. Pair a state color with text and a symbol. Reserve warning and failure colors for actual events. |
| Depth | Use dividers between task rows. Give a decision one surface. Keep glass off transcript rows. Preserve contrast with Reduce Transparency. |
| Motion | Use Theme.Motion for feedback, transitions and fades. Keep message geometry stable when the drawer opens. Use a fade or no motion with Reduce Motion. |

## Navigation

Use [HomeNavigation](../../Kessik/Components/HomeNavigation.swift) in Home, Chat and
Tasks. Keep Home first, Chat second and Tasks third. Keep all three controls in
place and mark the current page. The same symbols identify these pages in the
sidebar. Keep the menu button at the upper left. Detail pages use Back.

The default places the three controls on glass at the upper right. Settings > Tabs >
Move navigation to the bottom moves the group on all three pages. Keep the same
order for both choices. Keep the draft through a page change. A second tap on
Chat returns to the latest message. The version at the bottom can collapse when
reading history and moves away while the keyboard is up.

Keep scene controls with the landscape. Tap the scene for a full view. Clear display
hides the buttons. A tap brings them back. Edit and Settings > Landscape open the
same editor. Keep Add landscape available when the owner chooses None.

## Conversation behavior

Keep the conversation as the primary reading surface. The center mark opens the
profile. The composer stays above the keyboard.

| Situation | Visible evidence and next action |
| --- | --- |
| No successful read yet | Loading indicator or error with Retry. Only a successful empty result can say there are no records. |
| Refresh failed | Keep the last successful content where it is safe. Label its age. Retry reads the same task. |
| Working or queued | Show the last worker update or actual dependency. Use a fraction only when the worker knows the total. |
| Question | Name the project and show the question where it arose. Open the task for the checked answer path. An explicit request for pending work can list it again. |
| Worker idle | State that the worker stopped. Do not claim success. |
| Ready for review | State what needs review and open the supporting evidence. Review rules belong to the selected project and account. |
| Verified | Show the result and the evidence. Skip review only when the rule allows it. |
| Failure or disconnect | Explain what failed and what was saved. Reconnect to the existing task before proposing a new run. |
| Reading history | Preserve the reading position. Use the down arrow to return to the end. A pending draft keeps the Send control. |

Some of these states require evidence from the server. Never populate the app with
the example data from a design preview. A read, an approval and a retry of a write
are separate operations.

## Check a change

1. Open Settings > Design gallery in a Home debug build. It uses local examples.
   Check the type and spacing samples, both appearances, a different profile color and larger text. Switch the
   page state and try recovery. No sample action may start a job or change a saved setting.
2. Check the real screen with a long title, a multiline draft and a failed read.
   Use VoiceOver, Reduce Motion and the largest text size the control supports.
3. For chat, read older messages, return to the latest, open the keyboard and
   switch to Tasks and back. Keep the last line above the composer.
4. Reuse a component if the action and state mean the same thing. Add a variant
   when the layout must change. For a new control, name the interaction missing
   from the current set and add its example to the gallery.

The gallery is a development tool. Keep it out of Release and the public target.
An example does not count as approval of a screen or a screenshot baseline.
