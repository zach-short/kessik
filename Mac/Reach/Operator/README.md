# Offline Reach operator

Build from the repository root with `wk run --slot xcode -- bash Mac/Reach/Operator/build.sh`. The executable uses the same Engine.swift, Question.swift and UI/Notes.swift as the standalone product. The only additional Swift source is Operator.swift. It imports Foundation. It has no desktop driver, app launch, clipboard, network or script execution code. The scenario identifier is ignored.

Use a working directory that contains only the supplied PROTOCOL.md and public/rules.md. The prepared directory on the mini is `Mac/Reach/build/91503/public-only`. Start the executable by absolute path in that directory. The harness provides the start line and one JSON reply per call.

~~~sh
cd /Users/zachshort/.codex/worktrees/kessik-03-reach/kessik/Mac/Reach/build/91503/public-only
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' ../reach-operator
~~~

The transport presents one synthetic Desktop project. Reach requests a source by app when it needs evidence. The adapter uses visible names and the request to narrow candidate windows and items. If the request does not select a window, a unique window is required. Within it the active item is the default. Only iTerm2 output and Chrome sections are read. The adapter preserves explicit heading and body boundaries. It checks desktop stability before and after each read.

An observation can supply a correction as text or a message with a text field. The adapter replays the conversation on fresh evidence within the same request. It stops on active input, a stop signal, changed desktop identity, a lost permission or too many revisions. It cannot carry history across separate start packets. It does not inspect the scenario identifier to decide what to do.

A verified lookup returns `answered`. A missing decision returns `asked` with choices. A proposed raise asks for confirmation and changes no window. A preview uses `say` followed by `blocked` to indicate manual transfer. A missing source and an unsupported operation have separate explanations. The operator never emits `act`. It cannot record, submit, type, press keys or save a draft. See [the comparison](../Questions.md) for reproduction and limits.

Run `python3 -IB Mac/Reach/Operator/smoke.py` from the repository root after preparing the public directory and building. Only the smoke driver needs Python 3. It exercises fictional data and rejects any unexpected operation.
