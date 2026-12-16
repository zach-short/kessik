#if DEBUG && targetEnvironment(simulator)
import Foundation

/// The named states of Kessik Home (docs/design/ui-verification-2026-12-11.md section 3.3). All
/// made up. Each stands on the sample flags, so no screen asks a Mac for anything, and its times
/// are fixed, so two launches draw the same screen.
enum UITestFixtures {
    static var all: [UITestFixture] {
        // Keep this line long, so scripts/check-public.sh finds this file in a Release build.
        NSLog("KessikFixture: the Kessik Home fixtures are read for this launch")
        return chats + tasks + jobs + sessions + pages + flags + workerScreens + suggestions + sameTitle
    }

    private static let sample = "-KessikSampleTasks"
    private static let openTasks = "-KessikSampleOpenTasks"
    private static let showAll = "-KessikSampleAll"
    private static let sessionsFlag = "-KessikSampleSessions"

    // MARK: States

    private static var chats: [UITestFixture] {
        [
            fixture("liveChatTask") {
                TaskSampleData(jobs: [job(81, "sample-app", "Check the layout", "started", "started")], chat: [
                    message(1, "user", "Check the layout."),
                    message(2, "card", "", card: card(81, "started", "Check the layout")),
                ])
            },
            fixture("emptyChat") { TaskSampleData() },
            fixture("shortChat") {
                TaskSampleData(chat: [
                    message(1, "user", "What is on the list for today?"),
                    message(2, "assistant", "Two things: water the plants and read the draft."),
                    message(3, "user", "Thanks."),
                ])
            },
            fixture("longChat") { longChat },
            fixture("geometryChat") { TaskSampleData(chat: geometry) },
            fixture("thinking") {
                TaskSampleData(chat: [message(1, "user", "Sum up the draft in three lines.")], thinking: true)
            },
            fixture("lateReply") {
                var data = longChat
                data.late = message(500, "assistant", "One more thing: the draft is ready to read.")
                return data
            },
            fixture("lateCard") {
                var data = longChat
                data.late = message(500, "assistant", "", card: card(61, "proposed", "Add a short hint under the add field"))
                return data
            },
        ]
    }

    private static var tasks: [UITestFixture] {
        var long = fixture("longTasks", flags: [showAll, openTasks]) { longTasks }
        long.settings = seen(longTasks.jobs.filter { longTasks.seenJobs.contains($0.id) })
        return [
            long,
            fixture("waitingJob", tab: .tasks) {
                TaskSampleData(jobs: [job(71, "sample-app", "Pick a color for the empty state", "waiting", "needs")])
            },
        ]
    }

    private static var jobs: [UITestFixture] {
        [
            fixture("jobsList", tab: .tasks) { TaskSampleData(jobs: manyJobs(4)) },
            fixture("jobsMany", tab: .tasks) { TaskSampleData(jobs: manyJobs(30)) },
            fixture("jobsSelect", tab: .tasks) { TaskSampleData(jobs: manyJobs(30), selectsJobs: true) },
        ]
    }

    private static var sessions: [UITestFixture] {
        // No Working row: its symbol turns all the time.
        let states: [SessionState] = [.needsInput, .yourTurn, .yourTurn, .unknown, .unknown, .shell]
        let many: [[SessionsSample.Row]] = [0, 1].map { mac in
            states.enumerated().map { index, state in
                // One session of the twelve needs input.
                let shown: SessionState = mac == 1 && state == .needsInput ? .yourTurn : state
                return ("task-\(mac * 6 + index + 1)", shown, Double(index * 7 + mac + 2))
            }
        }
        return [
            UITestFixture(name: "sessionsMany", flags: [sessionsFlag], apply: { SessionsSample.fixture = many }),
            UITestFixture(name: "sessionsEmpty", flags: [sessionsFlag], apply: { SessionsSample.fixture = [[], []] }),
        ]
    }

    private static var pages: [UITestFixture] {
        var connected = fixture("connectedAssistant") {
            TaskSampleData(jobs: [job(62, "sample-app", "Tidy the settings page", "finished", "stop")], chat: [
                message(1, "user", "Tidy the settings page."),
                message(2, "assistant", "One job. It runs on its own."),
                message(3, "assistant", "", card: card(62, "finished", "Tidy the settings page")),
                message(4, "user", "Thanks."),
            ])
        }
        connected.connected = true
        let handoff = fixture("handoffCard") {
            TaskSampleData(chat: [
                message(1, "user", "Write a test for the empty state."),
                message(2, "assistant", "Here is the job. Nothing starts until you approve it."),
                message(3, "assistant", "", card: card(64, "proposed", "Write a test for the empty state")),
            ])
        }
        return [
            connected,
            handoff,
            UITestFixture(name: "drawerPages", flags: [sample], settings: [SettingsKey.remoteEnabled: true]),
            UITestFixture(name: "settings", open: .settings([], setup: nil)),
            UITestFixture(name: "settingsPush", open: .settings([.appearance], setup: nil)),
        ]
    }

    // MARK: Row 185

    /// The seven completed-task cases of row 182, each one task on the Tasks tab. Open the task to
    /// see its page: the same final line "Result: Done. All tests pass." with different evidence on
    /// the worker's screen. Disposable screens, read by the same code as a live pane read.
    private static var workerScreens: [UITestFixture] {
        WorkerScreen.cases.map { item in
            fixture(item.fixture, tab: .tasks) {
                TaskSampleData(jobs: [job(item.job, "sample-app", WorkerScreen.task, item.status, item.event)],
                               screens: item.screen.map { [item.job: $0] } ?? [:])
            }
        }
    }

    /// Chats whose last reply recommends places to open (row 166's one-tap suggestions). Only the
    /// phone's own reads turn a named target into a `chat.suggestion` button; these fixtures give
    /// it those reads. One reply holds at most three, and a numbered draft replaces the Drafts
    /// page, so the four kinds take two chats.
    private static var suggestions: [UITestFixture] {
        let reads = TaskSampleData.SuggestionReads(repos: ["sample-app", "sample-site"], drafts: [
            Assistant.Draft(id: 12, kind: "draft_reply", createdAt: time(12), account: "mail_a",
                            subject: "Lease renewal", sender: "sender@example.com", classification: nil, reason: "",
                            urgent: false, body: "", event: nil, review: nil, accountName: "Home"),
        ])
        let jobs = [job(91, "sample-app", "Tidy the settings page", "waiting", "stop")]
        return [
            fixture("chatSuggestions") {
                TaskSampleData(jobs: jobs, chat: [
                    message(1, "user", "What should I look at first this morning?"),
                    message(2, "assistant", "Check task 91 first: the worker stopped and waits for you. "
                            + "Then open project sample-app, and read draft 12 before noon."),
                ], suggestionReads: reads)
            },
            fixture("chatSuggestionDrafts") {
                TaskSampleData(jobs: jobs, chat: [
                    message(1, "user", "Anything in the mail?"),
                    message(2, "assistant", "One reply is ready. Review your drafts when you have a minute."),
                ], suggestionReads: reads)
            },
        ]
    }

    /// Two tasks with the same title in two projects, and a recently archived task, in one chat and
    /// on the Tasks tab (row 181).
    private static var sameTitle: [UITestFixture] {
        let title = "Fix the sort order in the task list"
        var archived = card(93, "finished", "Rotate the build log every week")
        archived.archivedAt = time(50)
        var siteCard = card(92, "waiting", title)
        siteCard.repo = "sample-site"
        siteCard.path = "/tmp/sample-site"
        return [
            fixture("sameTitleTasks") {
                TaskSampleData(jobs: [job(91, "sample-app", title, "waiting", "stop"),
                                      job(92, "sample-site", title, "waiting", "stop")], chat: [
                    message(1, "user", "Fix the sort order in the task list, in both projects."),
                    message(2, "assistant", "Two jobs, one for each project."),
                    message(3, "assistant", "", card: card(91, "waiting", title)),
                    message(4, "assistant", "", card: siteCard),
                    message(5, "user", "And stop rotating the build log."),
                    message(6, "assistant", "Done. That task is archived."),
                    message(7, "assistant", "", card: archived),
                ])
            },
        ]
    }

    /// One state for each sample flag of Kessik Home, with the flags it needs to be on screen.
    private static var flags: [UITestFixture] {
        let seenSamples: [String: Any] = [
            "taskSeen": Dictionary(uniqueKeysWithValues: TaskSamples.seenJobs.map {
                (TaskSeenStore.recordKey(mac: nil, job: $0), [ISO8601DateFormatter().string(from: .now)])
            }),
        ]
        func flag(_ name: String, _ flags: Set<String>, open: AgentTarget? = nil) -> UITestFixture {
            UITestFixture(name: name, flags: flags, settings: seenSamples, open: open)
        }
        return [
            flag("sampleTasks", [sample]),
            flag("sampleTasksEmpty", ["-KessikSampleTasksEmpty", openTasks]),
            flag("sampleProposed", ["-KessikSampleProposed"]),
            flag("sampleOpenTasks", [sample, openTasks]),
            flag("sampleThread", [sample, "-KessikSampleThread"]),
            flag("sampleAll", [sample, showAll, openTasks]),
            flag("sampleDone", [sample, showAll, "-KessikSampleDone", openTasks]),
            flag("sampleCapabilities", ["-KessikSampleCapabilities"], open: .sheet(.capabilities)),
        ]
    }

    // MARK: Parts

    @MainActor
    static func followTask(_ watch: ChatTaskWatch, chats: ChatList) async {
        let events = [("started", "started"), ("waiting", "needs"), ("finished", "end")]
        for (step, event) in events.enumerated() {
            guard !Task.isCancelled, chats.taskWatch == watch else { return }
            var current = job(81, "sample-app", "Check the layout", event.0, event.1)
            current.updatedAt = time(81 + step)
            let update = ChatTaskWatch.Update(watch: watch, jobs: [current], attempt: step)
            chats.taskUpdate = update
            guard update.delay != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if step == 1, !Task.isCancelled, chats.taskWatch == watch {
                chats.taskUpdate = .init(watch: watch, jobs: [], attempt: step, failed: true)
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// A state whose chat, tasks and jobs are `data`.
    private static func fixture(_ name: String, flags: Set<String> = [], tab: ShellTab? = nil,
                                data: @escaping () -> TaskSampleData) -> UITestFixture {
        UITestFixture(name: name, flags: flags.union([sample]), tab: tab, apply: { TaskSamples.fixture = data() })
    }

    /// The seen records that draw these ended jobs as Done.
    private static func seen(_ jobs: [Assistant.Job]) -> [String: Any] {
        ["taskSeen": Dictionary(uniqueKeysWithValues: jobs.map {
            (TaskSeenStore.recordKey(mac: nil, job: $0.id), [$0.updatedAt])
        })]
    }

    /// A fixed time, `minutes` after the start of one day.
    private static func time(_ minutes: Int) -> String {
        String(format: "2026-01-15T%02d:%02d:00+00:00", 8 + minutes / 60 % 12, minutes % 60)
    }

    private static func job(_ id: Int, _ repo: String, _ task: String, _ status: String, _ event: String) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/tmp/\(repo)", tier: "Default", model: "opus",
                      task: task, status: status, lastEvent: event, updatedAt: time(id), archivedAt: nil)
    }

    private static func card(_ id: Int, _ status: String, _ task: String) -> Assistant.Card {
        Assistant.Card(id: id, repo: "sample-app", path: "/tmp/sample-app", tier: "Default", task: task,
                       warnings: [], status: status, lastEvent: status == "finished" ? "stop" : nil)
    }

    private static func message(_ id: Int, _ role: String, _ text: String, card: Assistant.Card? = nil) -> Assistant.Message {
        Assistant.Message(id: id, role: role, text: text, cardId: card?.id, createdAt: time(id % 60), card: card)
    }

    /// Ten messages that fit above the chat box, so the chat has nothing to scroll.
    private static var geometry: [Assistant.Message] {
        if SampleFlag.on("-KessikPreviewQuestion") {
            var rows = (1...24).map { message($0, $0 % 2 == 1 ? "assistant" : "user", "Earlier message \($0).") }
            rows[23] = message(24, "user", "Change something in the sample app repo readme")
            var question = message(25, "assistant", "Which change should I propose for sample-app? I recommend **Remove the README greeting**. I found a stray greeting in README.md. Removing it leaves the instructions intact.")
            question.tainted = false
            question.choices = ["Remove the README greeting", "Link NOTES.md in the README", "Add a README usage example"]
            rows.append(question)
            return rows
        }
        let wrapping = "This bubble of my own is long enough that it has to wrap onto a second line and a third."
        let long = "A long reply from the assistant runs the full width of the page. It wraps over several lines, "
            + "so the left edge and the right edge of plain text can be measured against the bubbles."
        let texts = ["Ok", "A short reply.", "A bubble of middle width", long, wrapping,
                     "Done.", "Yes", "Another short reply.", "Thanks a lot", "Any time."]
        return texts.enumerated().map { message($0.offset + 1, $0.offset % 2 == 0 ? "user" : "assistant", $0.element) }
    }

    /// 120 messages and one older page of 30.
    private static var longChat: TaskSampleData {
        let three = "The first line of a reply.\nThe second line of it.\nAnd the third."
        let twenty = (1...20).map { "Line \($0) of a long reply." }.joined(separator: "\n")
        let code = "```\nfor item in items where item.isReady && item.count > 0 { send(item, to: outbox, retries: 3) }\n```"
        let list = "- water the plants\n- read the draft\n- send the notes"
        func text(_ id: Int) -> String {
            switch id % 12 {
            case 3: three
            case 5: twenty
            case 7: code
            case 9: list
            default: "Message \(id)."
            }
        }
        func row(_ id: Int) -> Assistant.Message { message(id, id % 2 == 0 ? "user" : "assistant", text(id)) }
        var chat = (31...150).map(row)
        // A task link and a card, near the end so they are on screen at launch.
        chat[115] = message(146, "assistant", "", card: card(62, "finished", "Tidy the settings page"))
        chat[117] = message(148, "assistant", "", card: card(63, "proposed", "Write a test for the empty state"))
        return TaskSampleData(jobs: [job(62, "sample-app", "Tidy the settings page", "finished", "stop")],
                              chat: chat, older: (1...30).map(row))
    }

    /// 60 tasks: two repos and the person's own notes, with Done ones. No Working job: its ring
    /// turns all the time.
    private static var longTasks: TaskSampleData {
        let kinds = [("waiting", "needs"), ("waiting", "stop"), ("finished", "stop"), ("failed", "end")]
        let jobs = (1...48).map { index in
            let kind = kinds[index % kinds.count]
            return job(100 + index, index % 2 == 0 ? "sample-app" : "sample-site",
                       "Sample task number \(index)", kind.0, kind.1)
        }
        let notes = (1...12).map { index in
            Assistant.Task(id: 200 + index, title: "Sample note number \(index)", repo: nil, due: nil,
                           done: index % 4 == 0, createdAt: time(index),
                           finishedAt: index % 4 == 0 ? time(index + 30) : nil)
        }
        let done = jobs.filter { $0.status == "finished" }.prefix(6).map(\.id)
        return TaskSampleData(jobs: jobs, notes: notes, seenJobs: Set(done))
    }

    private static func manyJobs(_ count: Int) -> [Assistant.Job] {
        let kinds = [("waiting", "needs"), ("started", "started"), ("finished", "stop"), ("failed", "end")]
        return (1...count).map { index in
            let kind = kinds[index % kinds.count]
            return job(index, index % 3 == 0 ? "sample-site" : "sample-app",
                       "Sample job number \(index): make one small change and check it", kind.0, kind.1)
        }
    }
}

/// The worker screens of row 182's seven cases, as `CompletedTaskAnswerTests` frames them. Made up.
private enum WorkerScreen {
    struct Case {
        let fixture: String; let job: Int; let status: String; let event: String; let screen: String?
    }

    static let task = "Fix the sort order in the task list"
    static let finalLine = "Result: Done. All tests pass."
    static let idleBox = """

    ────────────────────────────────────────────────────
    ❯\u{0020}
    ────────────────────────────────────────────────────
      ? for shortcuts
    """
    static let edit = """
    ⏺ Update(Sources/Sort.swift)
      ⎿  Updated Sources/Sort.swift with 4 additions and 2 removals
    """
    static let testPass = """
    ⏺ Bash(swift test)
      ⎿  Building for debugging...
         Test Suite 'All tests' passed at 2026-12-15 02:10:41.
         Executed 41 tests, with 0 failures (0 unexpected) in 3.2 seconds
    """
    static let approval = """
    ────────────────────────────────────────────────────
     Bash command
     Push the change
    ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
     │ git push origin main
    ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
     Do you want to proceed?
     ❯ 1. Yes
       2. No

     tab to amend · esc to cancel
    """

    /// The prompt, the work, then the same optimistic final line and the idle input box.
    static func screen(_ body: String) -> String {
        "❯ " + task + "\n\n" + body + "\n\n⏺ " + finalLine + "\n" + idleBox
    }

    static let cases = [
        Case(fixture: "workerPass", job: 181, status: "waiting", event: "stop",
             screen: screen(edit + "\n\n" + testPass)),
        Case(fixture: "workerSkipped", job: 182, status: "waiting", event: "stop",
             screen: screen(edit + "\n\n⏺ Bash(npm test)\n  ⎿  > demo@1.0.0 test\n     > jest\n     No tests found, exiting with code 0")),
        Case(fixture: "workerLaterFailed", job: 183, status: "waiting", event: "stop",
             screen: screen(edit + "\n\n" + testPass
                            + "\n\n⏺ Bash(swift build -c release)\n  ⎿  Error: Exit code 1\n     error: cannot find 'legacySort' in scope")),
        Case(fixture: "workerPartial", job: 184, status: "waiting", event: "stop",
             screen: screen(edit + "\n\n⏺ Update(Sources/Filter.swift)\n  ⎿  Error: String to replace not found in file.\n\n" + testPass)),
        Case(fixture: "workerPlainStop", job: 185, status: "waiting", event: "stop",
             screen: screen("⏺ I looked at the sort code.")),
        Case(fixture: "workerApproval", job: 186, status: "waiting", event: "needs",
             screen: "⏺ " + finalLine + "\n\n" + approval),
        // A finished job has no screen.
        Case(fixture: "workerNoScreen", job: 187, status: "finished", event: "stop", screen: nil),
    ]
}
#endif
