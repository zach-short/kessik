# Kessik Mac preview

This native SwiftUI app is an offline interaction test. It shares the landscape renderer with Kessik Home. It has no server connection, file access to projects, provider credentials or paid model calls. Window state is temporary.

Run `bash Mac/build.sh` from the repository root to build `build/Kessik Mac Preview.app`. This ad hoc signature is for local testing. To check the routing logic and render a sample window on the Mac, run the following commands from the same folder.

```sh
swiftc -parse-as-library -D PREVIEW_CHECK Mac/RunPlan.swift Mac/Desk.swift Mac/PreviewChecks.swift Kessik/Features/Assistant/TideScene.swift -o build/desk-check
build/desk-check
```

## Try the flow

1. Select the Home transition task. Pause it and check that the choices stop accepting input. Resume it and choose an answer. The preview records one answer.
2. Start a new task. Choose Managed and select a builder. The right column shows who would receive the request.
3. Start the text with `@agent`. The assignment changes to the local agent. The same word in the middle of a request does not switch routes. Keep on this Mac also selects a local route.
4. Save the preview task. It stays a draft. Closing the window clears it.

## Next integration

Keep state on the mini. Build one task record for the phone and Mac. Include the project, checkout, request, owner, status, next action, question ID, version and allowed replies. Separate a question about the product from a request for access. Use a checked reply with an idempotency key. Reject a stale version or a reply for a different account.

The first test should send a synthetic question to both clients. Answer it on the phone. The Mac must show the answer after a reconnect and reject a second reply. The task must survive a closed provider session. Neither client may start a job or change a permission during this test.

The manager can propose work. The service owns permissions, privacy, spending limits, pause and resume. Use the existing project policy at dispatch. Never infer permission to move work to a different model from a refusal, a tool result or an attachment. Keep the local evaluation separate from live work.
