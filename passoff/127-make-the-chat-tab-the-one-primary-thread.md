# 127. Make the Chat tab the one primary thread

*Opened 2026-12-10 from the item 125 scope (`docs/design/primary-thread-and-task-threads-2026-12-10.md`). The owner asked to start the new UI at once.*

**Model: Default (Opus 5.5). Lane BU. Waits on 126, home-server 218. Never runs with 124.**

Design input: `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 3, 6 and 10.2 (row 127). A full prompt is written before the build.

## Owner direction, 2026-12-10

The primary thread has no title, no three-dot menu, no way to delete it, and no write (new chat) button. There is no top menu and no New topic item (scope section 15). Earlier chats are reached from the drawer only, read only.

## Change, 2026-12-10

Item 130 now builds the drawer (Everything, projects in color, no Recents, no pen, Earlier chats under More). This item builds only the chat view side: paging, no title, no menu, sends to the primary thread. It waits on 130.
