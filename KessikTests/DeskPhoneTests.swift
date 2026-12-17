import XCTest
@testable import Kessik

/// Tests for `kessik-phone` protocol encoding/decoding, cursor resumption, offline outbox,
/// duplicate-send recovery, once-only cross-device replies, and read-only guarantees using a
/// fake transport that replays recorded JSON lines.
@MainActor
final class DeskPhoneTests: XCTestCase {
    private let deskHost = Host(
        name: "Studio Desk",
        hostname: "studio.example.ts.net",
        username: "owner",
        kind: .desk,
        deskProgram: "/opt/kessik/apps/server/bin/kessik-phone"
    )

    private enum FakeError: Error {
        case connectionDropped
        case nonZeroExit
    }

    /// Replays recorded JSON lines (or errors) and records every wire line sent by the phone.
    @MainActor
    private final class FakeDeskTransport: DeskTransport {
        var isOnline: Bool = true
        private(set) var recordedLines: [String] = []
        private var handlers: [(String) throws -> String] = []

        func enqueue(_ response: String) {
            handlers.append { _ in response }
        }

        func enqueueError(_ error: Error) {
            handlers.append { _ in throw error }
        }

        func enqueue(_ handler: @escaping (String) throws -> String) {
            handlers.append(handler)
        }

        func run(line: String, on host: Host) async throws -> String {
            recordedLines.append(line)
            guard !handlers.isEmpty else {
                XCTFail("Unexpected transport call: \(line)")
                throw FakeError.connectionDropped
            }
            let next = handlers.removeFirst()
            return try next(line)
        }
    }

    // MARK: - Protocol encoding, decoding, and age calculation

    func testRequestEncodingSortsNestedKeysAndUsesShellSafeBase64URL() throws {
        let payload: [String: Any] = [
            "text": "Fix spacing; rm -rf ~ && echo $HOME",
            "request_id": "req-1",
            "project": "proj-1",
            "model": ["model": "claude-haiku-5-5", "instance": "claudeAgent"],
        ]
        let line = try DeskPhone.line("send", payload: payload)
        let parts = line.split(separator: " ", maxSplits: 1)
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts[0], "send")
        let encoded = String(parts[1])
        XCTAssertNil(encoded.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=;&$ ")))

        // Decode raw base64url bytes to confirm keys are sorted at every level.
        var b64 = encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem != 0 { b64 += String(repeating: "=", count: 4 - rem) }
        let jsonText = try String(decoding: XCTUnwrap(Data(base64Encoded: b64)), as: UTF8.self)
        XCTAssertEqual(
            jsonText,
            #"{"model":{"instance":"claudeAgent","model":"claude-haiku-5-5"},"project":"proj-1","request_id":"req-1","text":"Fix spacing; rm -rf ~ && echo $HOME"}"#
        )

        XCTAssertEqual(try DeskPhone.command(line), "kessik-phone \(line)")
        XCTAssertEqual(
            try DeskPhone.command(line, program: "/path/with space/kessik-phone"),
            "'/path/with space/kessik-phone' \(line)"
        )
        XCTAssertThrowsError(try DeskPhone.line("unknown"))
    }

    func testEnvelopeDecidesByOkAndDecodesStructuredErrors() throws {
        let okLine = """
        motd noise before json
        {"ok":true,"protocol":1,"verb":"status","read_at":"2026-12-16T12:00:00Z","cursor":12,"counts":{"projects":2,"tasks":3,"working":1,"waiting_on_you":1},"host":{"origin":"http://127.0.0.1:3773"}}
        """
        let status = try DeskPhone.decode(DeskPhone.StatusReply.self, from: okLine)
        XCTAssertEqual(status.cursor, 12)
        XCTAssertEqual(status.counts.waitingOnYou, 1)
        XCTAssertEqual(status.host?.origin, "http://127.0.0.1:3773")

        let waitingErr = #"{"ok":false,"protocol":1,"verb":"send","error":{"code":"waiting_on_question","message":"Answer the pending question first.","retryable":false,"detail":{"question_ids":["q-99"]}}}"#
        XCTAssertThrowsError(try DeskPhone.decode(DeskPhone.SendReply.self, from: waitingErr)) { error in
            guard case DeskPhone.WireError.protocolError(let proto) = error else {
                return XCTFail("Expected protocolError, got \(error)")
            }
            XCTAssertEqual(proto.code, "waiting_on_question")
            XCTAssertEqual(proto.questionIDs, ["q-99"])
            XCTAssertFalse(proto.retryable)
        }

        let noReplyErr = #"{"ok":false,"protocol":1,"verb":"send","error":{"code":"no_reply","message":"The Mac did not answer in time.","retryable":true}}"#
        XCTAssertThrowsError(try DeskPhone.decode(DeskPhone.SendReply.self, from: noReplyErr)) { error in
            XCTAssertTrue((error as? DeskPhone.WireError)?.isUncertain == true)
        }

        XCTAssertThrowsError(try DeskPhone.decode(DeskPhone.StatusReply.self, from: "no json here")) { error in
            XCTAssertEqual(error as? DeskPhone.WireError, .noJSONLine)
            XCTAssertTrue((error as? DeskPhone.WireError)?.isUncertain == true)
        }
    }

    func testEffectiveAgeAddsElapsedTimeSinceReadAtToAgeS() throws {
        let readAt = try XCTUnwrap(DeskPhone.parseDate("2026-12-16T12:00:00Z"))
        let now = try XCTUnwrap(DeskPhone.parseDate("2026-12-16T12:02:30Z")) // +150s
        let age = try XCTUnwrap(DeskPhone.effectiveAgeSeconds(readAt: readAt, ageS: 90, now: now))
        XCTAssertEqual(age, 240, accuracy: 0.001)
        XCTAssertEqual(DeskPhone.formatAge(age), "4m ago")
        XCTAssertEqual(DeskPhone.shortAge(age), "4m")
    }

    // MARK: - Duplicate send recovers without a second effect

    func testDuplicateSendRecoversWithoutSecondEffect() async throws {
        let transport = FakeDeskTransport()
        var ledgerEffects: [String: (seq: Int, text: String)] = [:]
        var nextSeq = 40

        // Attempt 1: ledger executes the command, then the SSH connection drops before the phone reads stdout.
        transport.enqueue { line in
            let payload = try XCTUnwrap(DeskPhone.decodePayload(from: line))
            let reqID = try XCTUnwrap(payload["request_id"] as? String)
            let text = try XCTUnwrap(payload["text"] as? String)
            if ledgerEffects[reqID] == nil {
                nextSeq += 1
                ledgerEffects[reqID] = (nextSeq, text)
            }
            throw FakeError.connectionDropped
        }

        // Attempt 2: resend with the exact same request_id replays the ledger receipt with recovered: true.
        transport.enqueue { line in
            let payload = try XCTUnwrap(DeskPhone.decodePayload(from: line))
            let reqID = try XCTUnwrap(payload["request_id"] as? String)
            let existing = try XCTUnwrap(ledgerEffects[reqID])
            return #"{"ok":true,"protocol":1,"verb":"send","request_id":"\#(reqID)","task_id":"task-1","kind":"steer","message_id":"msg-1","command_id":"phone:send:\#(reqID)","accepted_sequence":\#(existing.seq),"recovered":true,"delivery":"steer"}"#
        }

        let session = DeskTaskSession(
            host: deskHost,
            taskID: "task-1",
            projectName: "Kessik",
            transport: transport,
            makeRequestID: { "uuid-fixed-1" }
        )

        let firstRaw = await session.send(kind: .steer, text: "Use the second layout")
        let first = try XCTUnwrap(firstRaw)
        XCTAssertEqual(first.id, "uuid-fixed-1")
        XCTAssertEqual(first.state, .checkingArrival)
        XCTAssertEqual(first.state.headline, "Checking whether it arrived")

        let retriedRaw = await session.retryWrite(id: first.id)
        let retried = try XCTUnwrap(retriedRaw)
        XCTAssertEqual(retried.id, "uuid-fixed-1")
        XCTAssertEqual(
            retried.state,
            .accepted(workerName: "task-1", sequence: 41, delivery: "steer", recovered: true)
        )
        XCTAssertEqual(retried.state.headline, "Accepted by task-1 (recovered)")

        // Both attempts carried the exact same wire line (same request_id, same sorted payload).
        XCTAssertEqual(transport.recordedLines.count, 2)
        XCTAssertEqual(transport.recordedLines[0], transport.recordedLines[1])
        // The ledger only executed one effect.
        XCTAssertEqual(ledgerEffects.count, 1)
        XCTAssertEqual(ledgerEffects["uuid-fixed-1"]?.seq, 41)
    }

    // MARK: - Reply after another device answered shows recorded choice and disables controls

    func testReplyAfterAnotherDeviceAnsweredShowsRecordedChoiceAndDisablesControls() async throws {
        let transport = FakeDeskTransport()
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:00:00Z","cursor":10,"task":{"id":"task-7","project_id":"proj-1","title":"Refine mobile onboarding","status":"waiting","latest_run_id":"run-2","model":{"instance":"claudeAgent","model":"claude-sonnet-4-6"},"runtime_mode":"auto-accept-edits","updated_at":"2026-12-16T11:58:00Z","age_s":120},"facts":{"run_status":{"status":"waiting","started_at":"2026-12-16T11:55:00Z"},"worker_reply":{"text":"Which layout should I ship?"}},"verification":{"verified":false,"message":"Not verified. The bridge does not check the work."},"pending":[{"task_id":"task-7","task_title":"Refine mobile onboarding","question_id":"q-42","kind":"question","request_kind":"user_question","created_at":"2026-12-16T11:58:00Z","age_s":120,"answerable":true,"questions":[{"id":"layout","header":"Layout","question":"Which layout should I use?","options":[{"label":"Layout A","value":"layout_a"},{"label":"Layout B","value":"layout_b"}],"multi_select":false,"allow_custom":true}]}],"recent":[{"seq":9,"type":"message","role":"assistant","text":"Which layout should I ship?","at":"2026-12-16T11:58:00Z"}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"reply","request_id":"req-reply-1","question_id":"q-42","recovered":false,"already_answered":true,"recorded":{"status":"answered","resolved_at":"2026-12-16T11:59:30Z","answers":{"layout":"layout_b"}}}
        """)

        let session = DeskTaskSession(
            host: deskHost,
            taskID: "task-7",
            projectName: "Kessik",
            transport: transport,
            makeRequestID: { "req-reply-1" }
        )

        await session.refresh()
        XCTAssertEqual(session.pending.count, 1)
        let pendingQuestion = try XCTUnwrap(session.pending.first)
        XCTAssertTrue(session.canAnswer(pendingQuestion))

        let writeRaw = await session.replySingleQuestion(questionID: "q-42", answer: .single("layout_a"))
        let write = try XCTUnwrap(writeRaw)
        guard case .alreadyAnswered(let recorded) = write.state else {
            return XCTFail("Expected .alreadyAnswered, got \(write.state)")
        }
        XCTAssertEqual(write.state.headline, "Answered on another device")
        XCTAssertEqual(recorded?.summary, "layout_b")

        // Controls are now closed/disabled for q-42 and show the recorded choice from the other device.
        XCTAssertFalse(session.canAnswer(pendingQuestion))
        let resolution = try XCTUnwrap(session.resolutions["q-42"])
        XCTAssertTrue(resolution.alreadyAnsweredOnOtherDevice)
        XCTAssertEqual(resolution.summary, "layout_b")

        // Attempting to answer a second time must be a complete no-op (no transport call).
        let callCountBefore = transport.recordedLines.count
        let secondAttempt = await session.replySingleQuestion(questionID: "q-42", answer: .single("layout_a"))
        XCTAssertNil(secondAttempt)
        XCTAssertEqual(transport.recordedLines.count, callCountBefore)
    }

    // MARK: - Stale cursor fetches missed events and handles reset

    func testStaleCursorFetchesMissedEventsAndHandlesResetOnTaskAndList() async throws {
        let transport = FakeDeskTransport()

        // 1) DeskStore list: initial read -> incremental after -> reset.
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"projects","read_at":"2026-12-16T12:00:00Z","cursor":5,"projects":[{"id":"p1","title":"Kessik","path":"/work/kessik","tasks":2}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"tasks","read_at":"2026-12-16T12:00:00Z","cursor":10,"tasks":[{"id":"t1","project_id":"p1","title":"Task One","status":"running","working":true,"age_s":30},{"id":"t2","project_id":"p1","title":"Task Two","status":"idle","working":false,"age_s":60}]}
        """)
        // Delta read with after: 10 -> updates t1, adds t3, removes t2.
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"tasks","read_at":"2026-12-16T12:01:00Z","cursor":15,"tasks":[{"id":"t1","project_id":"p1","title":"Task One","status":"waiting","working":false,"waiting_on_you":{"question_id":"q1","kind":"question","since":"2026-12-16T12:00:45Z"},"age_s":15},{"id":"t3","project_id":"p1","title":"Task Three","status":"running","working":true,"age_s":5}],"removed":["t2"]}
        """)
        // Stale cursor read with after: 15 -> reset: true replaces whole list.
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"tasks","read_at":"2026-12-16T13:00:00Z","cursor":200,"reset":true,"tasks":[{"id":"t9","project_id":"p1","title":"Fresh Task","status":"completed","working":false,"age_s":10}]}
        """)

        let store = DeskStore(transport: transport)
        await store.refresh(host: deskHost)
        XCTAssertEqual(store.tasks.map(\.id), ["t1", "t2"])
        XCTAssertEqual(store.tasksCursor, 10)

        await store.refresh(host: deskHost)
        XCTAssertEqual(DeskPhone.decodePayload(from: transport.recordedLines[2])?["after"] as? Int, 10)
        XCTAssertEqual(store.tasks.map(\.id), ["t1", "t3"])
        XCTAssertTrue(store.tasks[0].isWaitingOnYou)
        XCTAssertEqual(store.tasksCursor, 15)

        await store.refresh(host: deskHost)
        XCTAssertEqual(DeskPhone.decodePayload(from: transport.recordedLines[3])?["after"] as? Int, 15)
        XCTAssertTrue(store.lastReset)
        XCTAssertEqual(store.tasks.map(\.id), ["t9"])
        XCTAssertEqual(store.tasksCursor, 200)

        // 2) DeskTaskSession: initial recent -> after cursor fetches missed events -> reset + truncated.
        let taskTransport = FakeDeskTransport()
        taskTransport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:00:00Z","cursor":20,"task":{"id":"t1","project_id":"p1","title":"Task One","status":"running","age_s":5},"facts":{"run_status":{"status":"running"},"process_exit":{"command":"swift test","exit_code":0},"files_changed_in_latest_run":["Kessik/App.swift"],"worker_reply":{"text":"Running checks"}},"verification":{"verified":false,"message":"Not verified."},"pending":[],"recent":[{"seq":20,"type":"message","role":"assistant","text":"Started work","at":"2026-12-16T11:59:55Z"}]}
        """)
        taskTransport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:02:00Z","cursor":23,"task":{"id":"t1","project_id":"p1","title":"Task One","status":"interrupted","age_s":12},"facts":{"run_status":{"status":"interrupted"}},"verification":{"verified":false,"message":"Not verified."},"pending":[],"events":[{"seq":21,"type":"command","command":"xcodebuild test","exit_code":1,"at":"2026-12-16T12:01:00Z"},{"seq":22,"type":"message","role":"assistant","text":"Stopped after test failure","at":"2026-12-16T12:01:48Z"}]}
        """)
        taskTransport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T14:00:00Z","cursor":500,"reset":true,"truncated":true,"task":{"id":"t1","project_id":"p1","title":"Task One","status":"completed","age_s":3},"facts":{"run_status":{"status":"completed"}},"verification":{"verified":false,"message":"Not verified."},"pending":[],"events":[{"seq":500,"type":"message","role":"assistant","text":"Latest snapshot","at":"2026-12-16T13:59:57Z"}]}
        """)

        let session = DeskTaskSession(host: deskHost, taskID: "t1", transport: taskTransport)
        await session.refresh()
        XCTAssertEqual(session.cursor, 20)
        XCTAssertEqual(session.timeline.map(\.seq), [20])
        XCTAssertEqual(session.facts.processExits.first?.exitCode, 0)
        XCTAssertEqual(session.facts.filesChangedInLatestRun, ["Kessik/App.swift"])

        await session.refresh()
        XCTAssertEqual(DeskPhone.decodePayload(from: taskTransport.recordedLines[1])?["after"] as? Int, 20)
        XCTAssertEqual(session.cursor, 23)
        XCTAssertEqual(session.timeline.map(\.seq), [20, 21, 22])
        XCTAssertTrue(session.isStoppedWithoutProof)

        await session.refresh()
        XCTAssertEqual(DeskPhone.decodePayload(from: taskTransport.recordedLines[2])?["after"] as? Int, 23)
        XCTAssertTrue(session.didReset)
        XCTAssertTrue(session.truncated)
        XCTAssertEqual(session.timeline.map(\.seq), [500])
        XCTAssertEqual(session.cursor, 500)
    }

    // MARK: - Offline send stays "Saved on this phone" and reads never write

    func testOfflineSendStaysSavedOnThisPhoneAndReadsNeverWrite() async throws {
        let transport = FakeDeskTransport()
        transport.isOnline = false

        let session = DeskTaskSession(
            host: deskHost,
            taskID: "t-offline",
            projectName: "Kessik",
            transport: transport,
            makeRequestID: { "req-offline-1" }
        )

        let savedRaw = await session.send(kind: .ask, text: "Why did you pick that module?")
        let saved = try XCTUnwrap(savedRaw)
        XCTAssertEqual(saved.state, .savedOnPhone)
        XCTAssertEqual(saved.state.headline, "Saved on this phone")
        XCTAssertTrue(saved.state.canRetry)
        XCTAssertTrue(saved.state.canCancel)
        XCTAssertTrue(transport.recordedLines.isEmpty, "Offline send must not touch transport")

        // Reconnect and run a read-only refresh: it must NOT send the saved write!
        transport.isOnline = true
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:10:00Z","cursor":30,"task":{"id":"t-offline","project_id":"p1","title":"Module cleanup","status":"running","age_s":10},"facts":{},"verification":{"verified":false,"message":"Not verified."},"pending":[],"recent":[]}
        """)
        await session.refresh()
        XCTAssertEqual(transport.recordedLines.count, 1)
        XCTAssertTrue(DeskPhone.isReadLine(transport.recordedLines[0]))
        XCTAssertEqual(session.writes.first?.state, .savedOnPhone, "Read must never dispatch saved writes")

        // Explicit retry now sends the ask with the original request_id and distinct delivery.
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"send","request_id":"req-offline-1","task_id":"t-offline","kind":"ask","message_id":"msg-9","command_id":"phone:send:req-offline-1","accepted_sequence":31,"recovered":false,"delivery":"queued_after_active_turn"}
        """)
        let sentRaw = await session.retryWrite(id: "req-offline-1")
        let sent = try XCTUnwrap(sentRaw)
        let sentPayload = try XCTUnwrap(DeskPhone.decodePayload(from: transport.recordedLines[1]))
        XCTAssertEqual(sentPayload["kind"] as? String, "ask")
        XCTAssertEqual(sentPayload["request_id"] as? String, "req-offline-1")
        XCTAssertEqual(
            sent.state,
            .accepted(workerName: "t-offline", sequence: 31, delivery: "queued_after_active_turn", recovered: false)
        )
        XCTAssertTrue(sent.state.detail.contains("Queued after current turn"))
    }

    // MARK: - Stop, approval reply, failed read preserves old data, and TaskItem mapping

    func testStopAndFailedReadPreservesCachedDataWithAge() async throws {
        let transport = FakeDeskTransport()
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:00:00Z","cursor":10,"task":{"id":"t-stop","project_id":"p1","title":"Long build","status":"running","age_s":20},"facts":{},"verification":{"verified":false,"message":"Not verified."},"pending":[],"recent":[]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"stop","request_id":"req-stop-1","task_id":"t-stop","command_id":"phone:stop:req-stop-1","accepted_sequence":11,"recovered":false}
        """)
        transport.enqueueError(FakeError.connectionDropped)

        let session = DeskTaskSession(
            host: deskHost,
            taskID: "t-stop",
            transport: transport,
            makeRequestID: { "req-stop-1" }
        )

        await session.refresh()
        XCTAssertTrue(session.isWorking)

        let stopRaw = await session.stop()
        let stopWrite = try XCTUnwrap(stopRaw)
        XCTAssertEqual(stopWrite.verb, "stop")
        XCTAssertEqual(
            stopWrite.state,
            .accepted(workerName: "Long build", sequence: 11, delivery: "stop", recovered: false)
        )

        // Subsequent failed refresh keeps cached task data and marks it stale.
        await session.refresh()
        XCTAssertNotNil(session.detail)
        XCTAssertTrue(session.isStale)
        XCTAssertEqual(session.consecutiveReadFailures, 1)
    }

    func testTaskItemMapsDeskStatesHonestlyWithoutClaimingVerification() throws {
        let readAt = try XCTUnwrap(DeskPhone.parseDate("2026-12-16T12:00:00Z"))
        let completed = DeskPhone.TaskSummary(
            id: "t-done",
            projectId: "p1",
            title: "Update docs",
            status: "completed",
            working: false,
            ageS: 45
        )
        let item = TaskItem(desk: completed, projectTitle: "Kessik", readAt: readAt)
        XCTAssertEqual(item.deskID, "t-done")
        XCTAssertEqual(item.stateWord, "Finished")
        XCTAssertFalse(item.verified)
        XCTAssertEqual(item.look.state, .finished)
        XCTAssertEqual(item.repo, "Kessik")

        let interrupted = DeskPhone.TaskSummary(
            id: "t-int",
            projectId: "p1",
            title: "Run migration",
            status: "interrupted",
            working: false,
            ageS: 10
        )
        XCTAssertEqual(TaskItem(desk: interrupted, projectTitle: "Kessik", readAt: readAt).stateWord, "Stopped")

        let waiting = DeskPhone.TaskSummary(
            id: "t-wait",
            projectId: "p1",
            title: "Choose API",
            status: "waiting",
            working: false,
            waitingOnYou: DeskPhone.WaitingOnYou(questionId: "q-1", kind: "question", since: "2026-12-16T11:59:00Z"),
            ageS: 60
        )
        let waitingItem = TaskItem(desk: waiting, projectTitle: "Kessik", readAt: readAt)
        XCTAssertEqual(waitingItem.stateWord, "Needs input")
        XCTAssertEqual(waitingItem.look.state, .needsInput)
    }

    func testArrayFactsApprovalReplyWaitingOnQuestionAndOfflineCreateTask() async throws {
        let transport = FakeDeskTransport()
        // Array-shaped facts + approval pending item.
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:00:00Z","cursor":7,"task":{"id":"t-app","project_id":"p1","title":"Deploy preview","status":"waiting","age_s":15},"facts":[{"kind":"run_status","status":"waiting"},{"kind":"process_exit","command":"npm test","exit_code":0},{"kind":"files_changed_in_latest_run","files":["src/a.ts","src/b.ts"]},{"kind":"worker_reply","text":"Ready to run build"}],"verification":"Not verified.","pending":[{"task_id":"t-app","question_id":"apr-1","kind":"approval","prompt":"Run deploy script?","reason":"Modifies preview environment","decisions":[{"decision":"accept","label":"Accept"},{"decision":"decline","label":"Decline"}],"age_s":15,"answerable":true}],"recent":[]}
        """)
        // Steer refused with waiting_on_question.
        transport.enqueue("""
        {"ok":false,"protocol":1,"verb":"send","error":{"code":"waiting_on_question","message":"Answer the open approval first.","retryable":false,"detail":{"question_ids":["apr-1"]}}}
        """)
        // Approval reply accepted once.
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"reply","request_id":"req-apr-1","question_id":"apr-1","recovered":false,"already_answered":false,"recorded":{"status":"approved","decision":"accept"},"accepted_sequence":8}
        """)

        var ids = ["req-steer-blocked", "req-apr-1"]
        let session = DeskTaskSession(
            host: deskHost,
            taskID: "t-app",
            transport: transport,
            makeRequestID: { ids.removeFirst() }
        )

        await session.refresh()
        XCTAssertEqual(session.facts.runStatus?.status, "waiting")
        XCTAssertEqual(session.facts.processExits.first?.command, "npm test")
        XCTAssertEqual(session.facts.filesChangedInLatestRun, ["src/a.ts", "src/b.ts"])
        XCTAssertEqual(session.facts.workerReply?.text, "Ready to run build")

        let blockedRaw = await session.send(kind: .steer, text: "Continue anyway")
        let blocked = try XCTUnwrap(blockedRaw)
        guard case .refused(let code, _, let retryable, let qids) = blocked.state else {
            return XCTFail("Expected waiting_on_question refusal, got \(blocked.state)")
        }
        XCTAssertEqual(code, "waiting_on_question")
        XCTAssertFalse(retryable)
        XCTAssertEqual(qids, ["apr-1"])

        let approvalRaw = await session.replyApproval(questionID: "apr-1", decision: "accept")
        let approval = try XCTUnwrap(approvalRaw)
        XCTAssertEqual(approval.state, .accepted(workerName: "Deploy preview", sequence: 8, delivery: "reply", recovered: false))
        XCTAssertEqual(session.resolutions["apr-1"]?.summary, "Accepted")
        XCTAssertFalse(session.canAnswer(try XCTUnwrap(session.pending.first)))

        // Offline createTask stays "Saved on this phone" and can be cancelled without hitting transport.
        let storeTransport = FakeDeskTransport()
        storeTransport.isOnline = false
        let store = DeskStore(transport: storeTransport, makeRequestID: { "req-new-1" })
        let createdRaw = await store.createTask(on: deskHost, project: "p1", text: "Add unit test", title: "Tests")
        let created = try XCTUnwrap(createdRaw)
        XCTAssertEqual(created.state, .savedOnPhone)
        XCTAssertEqual(created.state.headline, "Saved on this phone")
        XCTAssertTrue(storeTransport.recordedLines.isEmpty)
        store.cancelSavedNewTask(id: created.id)
        XCTAssertTrue(store.pendingNewTasks.isEmpty)
    }

    // MARK: - Fix 1: Persistent outbox across quit, reconnect flush, no duplicate sends, "Waiting to send"

    func testUnsentSteerAskAndReplyPersistAcrossAppQuitAndFlushOnReconnectWithoutDuplicate() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "desk-outbox-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }

        var recordedOptions: [Data.WritingOptions] = []
        let outbox = DeskWriteOutboxStore(directory: dir) { data, url, options in
            recordedOptions.append(options)
            try data.write(to: url, options: options)
        }

        // Launch 1: offline — user sends steer, ask, reply, and a new task.
        let offlineTransport = FakeDeskTransport()
        offlineTransport.isOnline = false
        var firstIDs = ["req-steer-1", "req-ask-1", "req-reply-1", "req-new-1"]
        let store1 = DeskStore(
            transport: offlineTransport,
            outbox: outbox,
            makeRequestID: { firstIDs.removeFirst() }
        )
        let summary = DeskPhone.TaskSummary(id: "t-persist", projectId: "p1", title: "Offline task", status: "waiting")
        let session1 = store1.session(for: summary, on: deskHost)

        let steerRaw = await session1.send(kind: .steer, text: "Use Cove styling")
        let steer = try XCTUnwrap(steerRaw)
        let askRaw = await session1.send(kind: .ask, text: "Why was this skipped?")
        let ask = try XCTUnwrap(askRaw)
        let replyRaw = await session1.replySingleQuestion(questionID: "q-7", answer: .single("option_a"))
        let reply = try XCTUnwrap(replyRaw)
        let createdRaw = await store1.createTask(on: deskHost, project: "p1", text: "Audit onboarding")
        let created = try XCTUnwrap(createdRaw)

        for write in [steer, ask, reply, created] {
            XCTAssertTrue(write.state.isWaitingToSend)
            XCTAssertEqual(write.state.waitingLabel, "Waiting to send")
        }
        XCTAssertTrue(offlineTransport.recordedLines.isEmpty)
        XCTAssertFalse(recordedOptions.isEmpty)
        XCTAssertTrue(recordedOptions.allSatisfy { $0.contains(.atomic) && $0.contains(.completeFileProtection) })

        // Duplicate reply to the same question while waiting to send is prevented.
        let pendingItem = DeskPhone.PendingItem(taskId: "t-persist", questionId: "q-7", kind: "question", answerable: true)
        XCTAssertFalse(session1.canAnswer(pendingItem))
        let duplicateReply = await session1.replySingleQuestion(questionID: "q-7", answer: .single("option_b"))
        XCTAssertNil(duplicateReply)

        // Launch 2 (simulated app quit + relaunch): fresh store & session load persisted writes from disk.
        let reconnectTransport = FakeDeskTransport()
        reconnectTransport.isOnline = true
        let store2 = DeskStore(transport: reconnectTransport, outbox: outbox)
        store2.reloadOutbox(for: deskHost.id)

        XCTAssertEqual(store2.pendingNewTasks.map(\.id), ["req-new-1"])
        XCTAssertEqual(store2.waitingWrites(for: "t-persist").map(\.id), ["req-reply-1", "req-ask-1", "req-steer-1"])
        XCTAssertEqual(store2.totalWaitingWriteCount, 4)

        // Another host must never see deskHost's persisted writes.
        let otherHost = Host(name: "Other Mac", hostname: "other.ts.net", username: "owner", kind: .desk)
        XCTAssertTrue(outbox.load(hostID: otherHost.id).isEmpty)

        let session2 = store2.session(for: summary, on: deskHost)
        XCTAssertEqual(session2.writes.map(\.id), ["req-reply-1", "req-ask-1", "req-steer-1"])
        XCTAssertTrue(session2.writes.allSatisfy { $0.state.waitingLabel == "Waiting to send" })
        XCTAssertFalse(session2.canAnswer(pendingItem))

        // Enqueue Mac confirmations for all 4 writes in chronological order: steer, ask, reply, newTask.
        reconnectTransport.enqueue(#"{"ok":true,"protocol":1,"verb":"send","request_id":"req-steer-1","task_id":"t-persist","kind":"steer","accepted_sequence":10,"recovered":false,"delivery":"steer"}"#)
        reconnectTransport.enqueue(#"{"ok":true,"protocol":1,"verb":"send","request_id":"req-ask-1","task_id":"t-persist","kind":"ask","accepted_sequence":11,"recovered":false,"delivery":"queued_after_active_turn"}"#)
        reconnectTransport.enqueue(#"{"ok":true,"protocol":1,"verb":"reply","request_id":"req-reply-1","question_id":"q-7","recovered":false,"already_answered":false,"recorded":{"status":"answered","answers":{"q":"option_a"}},"accepted_sequence":12}"#)
        reconnectTransport.enqueue(#"{"ok":true,"protocol":1,"verb":"send","request_id":"req-new-1","task_id":"t-new","accepted_sequence":13,"recovered":false}"#)

        let flushed = await store2.flushQueuedWrites(on: deskHost)
        XCTAssertEqual(flushed.count, 4)
        XCTAssertTrue(flushed.allSatisfy { $0.state.isConfirmedByMac && $0.state.waitingLabel == nil })

        // Verify exact original request_ids were sent once each.
        let sentRequestIDs = reconnectTransport.recordedLines.compactMap { DeskPhone.decodePayload(from: $0)?["request_id"] as? String }
        XCTAssertEqual(sentRequestIDs, ["req-steer-1", "req-ask-1", "req-reply-1", "req-new-1"])

        // Open session received live updates and disk outbox is now empty.
        XCTAssertTrue(session2.writes.allSatisfy { $0.state.isConfirmedByMac && !$0.state.isWaitingToSend })
        XCTAssertNotNil(session2.resolutions["q-7"])
        XCTAssertEqual(store2.totalWaitingWriteCount, 0)
        XCTAssertTrue(outbox.load(hostID: deskHost.id).isEmpty)

        // Flushing again or relaunching must never send any write a second time.
        let secondFlush = await store2.flushQueuedWrites(on: deskHost)
        XCTAssertTrue(secondFlush.isEmpty)
        XCTAssertEqual(reconnectTransport.recordedLines.count, 4)

        let store3 = DeskStore(transport: reconnectTransport, outbox: outbox)
        let thirdFlush = await store3.flushQueuedWrites(on: deskHost)
        XCTAssertTrue(thirdFlush.isEmpty)
        XCTAssertEqual(reconnectTransport.recordedLines.count, 4)
    }

    func testUncertainWritePersistsAcrossQuitAndRecoversWithOriginalRequestID() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "desk-outbox-drop-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        let outbox = DeskWriteOutboxStore(directory: dir)

        let dropTransport = FakeDeskTransport()
        dropTransport.enqueueError(FakeError.connectionDropped)
        let session1 = DeskTaskSession(
            host: deskHost,
            taskID: "t-drop",
            transport: dropTransport,
            outbox: outbox,
            makeRequestID: { "req-drop-keep" }
        )

        let droppedRaw = await session1.send(kind: .steer, text: "Keep this request ID")
        let dropped = try XCTUnwrap(droppedRaw)
        XCTAssertEqual(dropped.state, .checkingArrival)
        XCTAssertEqual(dropped.state.waitingLabel, "Waiting to send")
        let originalWireLine = dropped.wireLine

        // Relaunch: still waiting to send with exact same request_id and wireLine.
        let recoverTransport = FakeDeskTransport()
        recoverTransport.enqueue(#"{"ok":true,"protocol":1,"verb":"send","request_id":"req-drop-keep","task_id":"t-drop","kind":"steer","accepted_sequence":55,"recovered":true,"delivery":"steer"}"#)
        let session2 = DeskTaskSession(host: deskHost, taskID: "t-drop", transport: recoverTransport, outbox: outbox)
        XCTAssertEqual(session2.writes.count, 1)
        XCTAssertEqual(session2.writes[0].id, "req-drop-keep")
        XCTAssertEqual(session2.writes[0].wireLine, originalWireLine)
        XCTAssertEqual(session2.writes[0].state.waitingLabel, "Waiting to send")

        let flushed = await session2.flushQueuedWrites()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(recoverTransport.recordedLines, [originalWireLine])
        XCTAssertEqual(flushed[0].state, .accepted(workerName: "t-drop", sequence: 55, delivery: "steer", recovered: true))
        XCTAssertNil(flushed[0].state.waitingLabel)
        XCTAssertTrue(outbox.load(hostID: deskHost.id).isEmpty)
    }

    // MARK: - Fix 2: Desk tasks in Home (Cove) and compact task lines in Chat (Quiet)

    func testHomeFocusAndSuggestionsPrioritizeDeskDecisionsAndActiveTasks() throws {
        let now = try XCTUnwrap(DeskPhone.parseDate("2026-12-16T12:00:00Z"))
        let projects = [
            DeskPhone.Project(id: "p1", title: "Kessik"),
            DeskPhone.Project(id: "p2", title: "Website"),
        ]
        let completed = DeskPhone.TaskSummary(
            id: "t-done", projectId: "p1", title: "Old finished task", status: "completed", working: false, ageS: 300
        )
        let working = DeskPhone.TaskSummary(
            id: "t-run", projectId: "p1", title: "Refine onboarding spacing", status: "running", working: true,
            activity: "Editing layout", ageS: 30
        )
        let approval = DeskPhone.TaskSummary(
            id: "t-apr", projectId: "p1", title: "Run database migration", status: "waiting", working: false,
            waitingOnYou: DeskPhone.WaitingOnYou(questionId: "q-apr", kind: "approval", since: "2026-12-16T11:59:00Z"),
            ageS: 60
        )
        let question = DeskPhone.TaskSummary(
            id: "t-q", projectId: "p2", title: "Choose checkout copy", status: "waiting", working: false,
            waitingOnYou: DeskPhone.WaitingOnYou(questionId: "q-copy", kind: "question", since: "2026-12-16T11:58:00Z"),
            ageS: 120
        )

        // Lead focus picks the newest decision needing the person first.
        let lead = try XCTUnwrap(TideFocus.pickDesk([completed, working, question, approval], projects: projects, readAt: now, now: now))
        XCTAssertEqual(lead.deskID, "t-apr")
        XCTAssertEqual(lead.repo, "Kessik")
        XCTAssertEqual(lead.look.state, .needsInput)
        XCTAssertEqual(lead.workerUpdate, "Approval needed")

        // Remaining active tasks & decisions appear as Cove Home suggestions (even within same project).
        let suggestions = HomeSuggestion.rankedDesk(
            tasks: [completed, working, question, approval],
            projects: projects,
            readAt: now,
            excludingTaskID: lead.deskID,
            now: now
        )
        XCTAssertEqual(suggestions.map(\.deskTaskID), ["t-q", "t-run"])
        XCTAssertEqual(suggestions[0].repo, "Website")
        XCTAssertEqual(suggestions[0].reason, "Waiting for an answer")
        XCTAssertTrue(suggestions[0].urgent)
        XCTAssertEqual(suggestions[1].repo, "Kessik")
        XCTAssertEqual(suggestions[1].reason, "In progress")
        XCTAssertFalse(suggestions[1].urgent)

        // With only a completed task, Home shows no active Desk focus.
        XCTAssertNil(TideFocus.pickDesk([completed], projects: projects, readAt: now, now: now))
        XCTAssertEqual(DeskTaskSelection.waitingCount([completed, working, question, approval]), 2)
    }

    func testChatDeskTaskLinesPrioritizeDecisionsAndActiveWork() throws {
        let now = try XCTUnwrap(DeskPhone.parseDate("2026-12-16T12:00:00Z"))
        let projects = [DeskPhone.Project(id: "p1", title: "Kessik")]
        let idle = DeskPhone.TaskSummary(
            id: "t-idle", projectId: "p1", title: "Idle task", status: "idle", working: false, ageS: 100
        )
        let completed = DeskPhone.TaskSummary(
            id: "t-done", projectId: "p1", title: "Completed task", status: "completed", working: false, ageS: 50
        )
        let running = DeskPhone.TaskSummary(
            id: "t-run", projectId: "p1", title: "Build sidebar", status: "running", working: true,
            latestMessage: "Updating NavigationStack", ageS: 20
        )
        let waiting = DeskPhone.TaskSummary(
            id: "t-wait", projectId: "p1", title: "Approve release notes", status: "waiting", working: false,
            waitingOnYou: DeskPhone.WaitingOnYou(questionId: "q-1", kind: "approval", since: "2026-12-16T11:59:30Z"),
            ageS: 30
        )
        let recentFailed = DeskPhone.TaskSummary(
            id: "t-fail", projectId: "p1", title: "Run UI suite", status: "failed", working: false,
            lastError: "Simulator timed out", ageS: 600
        )
        let oldFailed = DeskPhone.TaskSummary(
            id: "t-old-fail", projectId: "p1", title: "Old failure", status: "failed", working: false,
            ageS: 100_000
        )

        let chatLines = DeskTaskSelection.chatItems(
            tasks: [idle, completed, oldFailed, running, recentFailed, waiting],
            projects: projects,
            readAt: now,
            now: now
        )
        XCTAssertEqual(chatLines.map(\.deskID), ["t-wait", "t-run", "t-fail"])
        XCTAssertEqual(chatLines[0].look.state, .needsInput)
        XCTAssertEqual(chatLines[0].detail, "Approval needed")
        XCTAssertEqual(chatLines[1].look.state, .working)
        XCTAssertEqual(chatLines[1].workerUpdate, "Updating NavigationStack")
        XCTAssertEqual(chatLines[2].look.state, .failed)
    }

    // MARK: - Fix 3: Foreground-only auto-refresh with `after` cursor

    func testOpenTaskForegroundAutoRefreshUsesAfterCursorAndStopsInBackground() async throws {
        let transport = FakeDeskTransport()
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:00:00Z","cursor":30,"task":{"id":"t-auto","project_id":"p1","title":"Watch build","status":"running","age_s":5},"facts":{},"verification":"Not verified.","pending":[],"recent":[{"seq":30,"type":"message","role":"assistant","text":"Building","at":"2026-12-16T11:59:55Z"}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:00:05Z","cursor":32,"task":{"id":"t-auto","project_id":"p1","title":"Watch build","status":"completed","age_s":1},"facts":{},"verification":"Not verified.","pending":[],"events":[{"seq":32,"type":"message","role":"assistant","text":"Done","at":"2026-12-16T12:00:04Z"}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"task","read_at":"2026-12-16T12:05:00Z","cursor":35,"task":{"id":"t-auto","project_id":"p1","title":"Watch build","status":"running","age_s":2},"facts":{},"verification":"Not verified.","pending":[],"events":[{"seq":35,"type":"message","role":"assistant","text":"Resumed","at":"2026-12-16T12:04:58Z"}]}
        """)

        let session = DeskTaskSession(host: deskHost, taskID: "t-auto", transport: transport)
        var inForeground = true
        var recordedIntervals: [Duration] = []

        // First foreground session: initial read (active -> 5s), then 1 tick (now idle -> 15s), then move to background.
        await session.runForegroundRefreshLoop(
            isForeground: { inForeground },
            sleep: { interval in
                recordedIntervals.append(interval)
                if recordedIntervals.count >= 2 {
                    inForeground = false
                }
            }
        )

        XCTAssertEqual(recordedIntervals, [DeskRefreshPolicy.openTaskActiveInterval, DeskRefreshPolicy.openTaskIdleInterval])
        XCTAssertEqual(transport.recordedLines.count, 2)
        XCTAssertNil(DeskPhone.decodePayload(from: transport.recordedLines[0])?["after"])
        XCTAssertEqual(DeskPhone.decodePayload(from: transport.recordedLines[1])?["after"] as? Int, 30)
        XCTAssertEqual(session.cursor, 32)

        // While in background: zero refreshes occur.
        await session.runForegroundRefreshLoop(
            isForeground: { inForeground },
            sleep: { _ in XCTFail("Must not sleep or refresh in background") }
        )
        XCTAssertEqual(transport.recordedLines.count, 2)

        // Return to foreground: immediately refreshes using the existing `after` cursor (32).
        inForeground = true
        await session.runForegroundRefreshLoop(
            isForeground: { inForeground },
            sleep: { _ in inForeground = false }
        )
        XCTAssertEqual(transport.recordedLines.count, 3)
        XCTAssertEqual(DeskPhone.decodePayload(from: transport.recordedLines[2])?["after"] as? Int, 32)
        XCTAssertEqual(session.cursor, 35)
        XCTAssertEqual(session.timeline.map(\.seq), [30, 32, 35])
        XCTAssertTrue(transport.recordedLines.allSatisfy(DeskPhone.isReadLine))
    }

    func testTaskListForegroundAutoRefreshUsesAfterCursorAndSkipsBackground() async throws {
        let transport = FakeDeskTransport()
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"projects","read_at":"2026-12-16T12:00:00Z","cursor":1,"projects":[{"id":"p1","title":"Kessik"}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"tasks","read_at":"2026-12-16T12:00:00Z","cursor":10,"tasks":[{"id":"t1","project_id":"p1","title":"Active task","status":"running","working":true,"age_s":5}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"tasks","read_at":"2026-12-16T12:00:10Z","cursor":12,"tasks":[{"id":"t1","project_id":"p1","title":"Active task","status":"completed","working":false,"age_s":2}]}
        """)
        transport.enqueue("""
        {"ok":true,"protocol":1,"verb":"tasks","read_at":"2026-12-16T12:03:00Z","cursor":14,"tasks":[{"id":"t2","project_id":"p1","title":"New foreground task","status":"running","working":true,"age_s":1}]}
        """)

        let store = DeskStore(transport: transport)
        var inForeground = true
        var recordedIntervals: [Duration] = []

        await store.runForegroundRefreshLoop(
            host: deskHost,
            isForeground: { inForeground },
            sleep: { interval in
                recordedIntervals.append(interval)
                if recordedIntervals.count >= 2 {
                    inForeground = false
                }
            }
        )

        XCTAssertEqual(recordedIntervals, [DeskRefreshPolicy.taskListActiveInterval, DeskRefreshPolicy.taskListIdleInterval])
        // projects + tasks (initial) + tasks (after: 10)
        XCTAssertEqual(transport.recordedLines.count, 3)
        XCTAssertEqual(DeskPhone.verb(of: transport.recordedLines[0]), "projects")
        XCTAssertEqual(DeskPhone.verb(of: transport.recordedLines[1]), "tasks")
        XCTAssertNil(DeskPhone.decodePayload(from: transport.recordedLines[1])?["after"])
        XCTAssertEqual(DeskPhone.verb(of: transport.recordedLines[2]), "tasks")
        XCTAssertEqual(DeskPhone.decodePayload(from: transport.recordedLines[2])?["after"] as? Int, 10)
        XCTAssertEqual(store.tasksCursor, 12)

        // Background: zero calls.
        await store.runForegroundRefreshLoop(
            host: deskHost,
            isForeground: { inForeground },
            sleep: { _ in XCTFail("Must not sleep or refresh in background") }
        )
        XCTAssertEqual(transport.recordedLines.count, 3)

        // Return to foreground: immediately uses `after: 12`.
        inForeground = true
        await store.runForegroundRefreshLoop(
            host: deskHost,
            isForeground: { inForeground },
            sleep: { _ in inForeground = false }
        )
        XCTAssertEqual(transport.recordedLines.count, 4)
        XCTAssertEqual(DeskPhone.decodePayload(from: transport.recordedLines[3])?["after"] as? Int, 12)
        XCTAssertEqual(store.tasksCursor, 14)
        XCTAssertEqual(store.tasks.map(\.id), ["t1", "t2"])
        XCTAssertTrue(transport.recordedLines.allSatisfy(DeskPhone.isReadLine))
    }

    // MARK: - Fix 4: Specific unreachable message and "Queue for reconnect" choice

    func testUnreachableMacShowsSpecificMessageAndOffersQueueForReconnectChoice() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "desk-unreachable-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        let outbox = DeskWriteOutboxStore(directory: dir)

        // 1) Specific read messages for each unreachability cause (never generic errors).
        let readTransport = FakeDeskTransport()
        readTransport.enqueueError(TimedOut())
        readTransport.enqueueError(MacLink.NeedsLogin())
        readTransport.enqueue(#"{"ok":false,"protocol":1,"verb":"task","error":{"code":"not_running","message":"Desk is stopped","retryable":true}}"#)

        let session = DeskTaskSession(
            host: deskHost,
            taskID: "t-reach",
            transport: readTransport,
            outbox: outbox,
            makeRequestID: { "req-reach-1" }
        )

        await session.refresh()
        XCTAssertEqual(session.unreachableReason, .macUnreachable)
        XCTAssertEqual(session.loadError, "Studio Desk is unreachable right now. It may be asleep, offline, or off Tailscale.")
        XCTAssertFalse(session.loadError?.contains("Connection failed") == true)

        await session.refresh()
        XCTAssertEqual(session.unreachableReason, .needsLogin)
        XCTAssertEqual(session.loadError, "Log in to Studio Desk in Sessions to read tasks from Kessik Desk.")

        await session.refresh()
        XCTAssertEqual(session.unreachableReason, .deskNotRunning)
        XCTAssertEqual(session.loadError, "Kessik Desk is not running on Studio Desk. Open Kessik Desk on your Mac to resume updates.")

        // 2) Send fails before reaching Mac -> saved with specific reason and offers "Queue for reconnect" choice.
        readTransport.enqueueError(DeskTransportError.unreachableBeforeSend(.macUnreachable))
        let attemptedRaw = await session.send(kind: .steer, text: "Check mobile contrast")
        let attempted = try XCTUnwrap(attemptedRaw)
        XCTAssertEqual(attempted.state, .savedOnPhone)
        XCTAssertTrue(attempted.needsQueueChoice)
        XCTAssertFalse(attempted.queuedForReconnect)
        XCTAssertEqual(attempted.unreachableReason, .macUnreachable)
        XCTAssertEqual(attempted.unreachableReason?.headline(hostName: deskHost.name), "Studio Desk is unreachable")
        XCTAssertTrue(attempted.unreachableReason?.message(hostName: deskHost.name).contains("Queue this for reconnect") == true)

        // Before the user taps "Queue for reconnect", flush does not auto-send it.
        let skipped = await session.flushQueuedWrites()
        XCTAssertTrue(skipped.isEmpty)

        // User chooses "Queue for reconnect": now shows "Waiting to send" and flushes on reconnect with same request_id.
        session.queueForReconnect(id: attempted.id)
        let queued = try XCTUnwrap(session.writes.first(where: { $0.id == attempted.id }))
        XCTAssertFalse(queued.needsQueueChoice)
        XCTAssertTrue(queued.queuedForReconnect)
        XCTAssertEqual(queued.displayWaitingLabel, "Waiting to send")

        readTransport.enqueue(#"{"ok":true,"protocol":1,"verb":"send","request_id":"req-reach-1","task_id":"t-reach","kind":"steer","accepted_sequence":70,"recovered":false,"delivery":"steer"}"#)
        let flushed = await session.flushQueuedWrites()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertEqual(flushed[0].id, "req-reach-1")
        XCTAssertTrue(flushed[0].state.isConfirmedByMac)
        XCTAssertNil(session.unreachableReason)
    }

    func testQueueSendAndNewTaskDirectlyWhenMacAlreadyUnreachable() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "desk-queue-direct-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        let outbox = DeskWriteOutboxStore(directory: dir)

        let transport = FakeDeskTransport()
        transport.enqueueError(DeskTransportError.unreachableBeforeSend(.deskNotRunning))

        var ids = ["req-direct-steer", "req-direct-new"]
        let store = DeskStore(transport: transport, outbox: outbox, makeRequestID: { ids.removeFirst() })
        await store.refresh(host: deskHost)
        XCTAssertEqual(store.unreachableReason, .deskNotRunning)
        XCTAssertEqual(store.activeUnreachableReason, .deskNotRunning)
        XCTAssertEqual(store.failure, "Kessik Desk is not running on Studio Desk. Open Kessik Desk on your Mac to resume updates.")

        let summary = DeskPhone.TaskSummary(id: "t-q", projectId: "p1", title: "Task", status: "running")
        let session = store.session(for: summary, on: deskHost)

        // Direct "Queue for reconnect" persists without touching transport.
        let callsBefore = transport.recordedLines.count
        let queuedSteer = try XCTUnwrap(session.queueSendForReconnect(kind: .steer, text: "Keep tabs fixed"))
        let queuedTask = try XCTUnwrap(store.queueNewTaskForReconnect(on: deskHost, project: "p1", text: "Verify dark mode", title: "Dark mode"))
        XCTAssertEqual(transport.recordedLines.count, callsBefore)
        XCTAssertEqual(queuedSteer.displayWaitingLabel, "Waiting to send")
        XCTAssertEqual(queuedTask.displayWaitingLabel, "Waiting to send")
        XCTAssertEqual(outbox.load(hostID: deskHost.id).count, 2)
    }
}
