# Later

Features the owner wants down the line. Not on the board yet. A row is written when the owner asks for one.

## Claude artifacts inside Kessik

Noted 2026-12-10. The owner asked whether Kessik can show their Claude artifacts inside the app, cleanly, or needs a link to the Claude app.

Options found, none tested:

1. A link. Kessik opens the artifact's claude.ai link, which opens in the Claude iOS app if that app takes the link, else in Safari. Always works; leaves Kessik. Test first whether the Claude app opens artifact links.
2. The claude.ai page in a web view inside Kessik. The web view signs in to claude.ai once and keeps the session. Interactive artifacts work. Risk: Google sign-in often refuses embedded web views; email sign-in usually works.
3. A local copy. A job on the Mac reads the artifact through the artifacts connector and saves its HTML; Kessik shows the file. Offline and native, but a copy, and artifacts that use claude.ai features (saved data, asking Claude, connectors) do not work.

Recommendation when it is picked up: option 2 as the main view, option 1 as the fallback, option 3 later for offline copies of static design pages. Scope first, with a device test of the sign-in and the link handling.
