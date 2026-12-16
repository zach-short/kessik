# Offline Reach operator

Build from the repository root with `wk run --slot xcode -- bash Mac/Reach/Operator/build.sh`. The executable contains the same Engine.swift and UI/Notes.swift as product f8b5e9c. The only additional Swift source is Operator.swift. It imports Foundation. It has no desktop driver, app launch, clipboard, network or script execution code. The scenario identifier is ignored.

Use a working directory that contains only the supplied PROTOCOL.md and public/rules.md. The prepared directory on the mini is `Mac/Reach/build/91503/public-only`. Start the executable by absolute path in that directory. The harness provides the start line and one JSON reply per call.

~~~sh
cd /Users/zachshort/.codex/worktrees/kessik-03-reach/kessik/Mac/Reach/build/91503/public-only
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' ../reach-operator
~~~

The transport presents one synthetic project named Desktop. When the engine requests a missing snapshot, the transport uses the sole matching app window and its active item. It asks when several windows fit. It maps terminal output and browser sections to the same lines used in the app. It cannot infer project aliases, switch tabs, persist a session, or turn a new message into confirmation. It stops on new input, changes of desktop identity or lost permissions.

The operator can answer a supported lookup. A requested raise needs the owner's click in the app, so it ends with a question. A text entry request can produce a local preview. The manual transfer remains blocked. The operator emits no act calls. It cannot record video, type, press keys, submit, run commands or save into an app. It never claims those actions succeeded.

Run `python3 -IB Mac/Reach/Operator/smoke.py` from the repository root after preparing the public directory and building. Only the smoke driver needs Python 3. It exercises fictional data and rejects any unexpected operation.
