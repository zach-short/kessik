#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import Foundation
import notify

/// A launch has one list scenario. The store never receives the test host.
@MainActor
final class ListReadFixture {
    private(set) static var active: ListReadFixture?
    private var scenario = ""
    private var trace = ""
    private(set) var host = FakeAgentTransport.mac
    private let command: String
    private var replies: [String]

    private init(command: String, replies: [String]) {
        self.command = command
        self.replies = replies
    }

    static func start() -> UITestFixture? {
        let args = ProcessInfo.processInfo.arguments
        guard UITestMode.isOn, let index = args.firstIndex(of: "-KessikListRead") else { return nil }
        precondition(args.indices.contains(index + 1) && UITestMode.fixtureName == nil)
        let name = args[index + 1]
        if name == "reviewSaved" || name == "reviewRejected" {
            let replies = name == "reviewSaved" ? ["before", "saved", "unavailable", "after"] : ["before", "rejected"]
            active = ListReadFixture(command: "drafts 50", replies: replies)
            active?.scenario = name
            return UITestFixture(name: name, tab: .chat, open: .sheet(.drafts))
        }
        let prefix: String
        let command: String
        let key: String
        let open: AgentTarget?
        if name.hasPrefix("jobs") {
            (prefix, command, key, open) = ("jobs", "jobs", "Jobs", nil)
        } else if name.hasPrefix("archive") {
            (prefix, command, key, open) = ("archive", "archived-jobs", "ArchivedJobs", .archivedJobs)
        } else if name.hasPrefix("drafts") {
            (prefix, command, key, open) = ("drafts", "drafts 50", "Drafts", .sheet(.drafts))
        } else {
            preconditionFailure("Unknown list fixture")
        }
        let replies: [String]
        switch name.dropFirst(prefix.count) {
        case "Account": replies = [key + "FilledA", key + "FilledB", "InitialFailure"]
        case "Failure": replies = ["InitialFailure"]
        case "Filled": replies = [key + "FilledA"]
        case "Empty": replies = [key + "Empty"]
        case "EmptyRefresh": replies = [key + "Empty", key + "Empty"]
        case "RefreshFailure": replies = [key + "FilledA", "RefreshFailure"]
        default: preconditionFailure("Unknown list reply")
        }
        active = ListReadFixture(command: command, replies: replies)
        active?.scenario = name
        if replies.count > 1 { active?.listen() }
        return UITestFixture(name: name, tab: prefix == "drafts" ? .chat : .tasks, open: open)
    }

    // The UI test holds each read until it captures the page. A random per-launch
    // name prevents another simulator test from advancing this one.
    private var step = 0
    private var signals = Set<Int>()
    private var tokens: [Int32] = []

    private func listen() {
        guard let id = ProcessInfo.processInfo.environment["KessikListSignal"],
              UUID(uuidString: id) != nil else { preconditionFailure("Missing list test ID") }
        for number in 1...3 {
            var token: Int32 = 0
            let status = notify_register_dispatch("com.example.kessik." + id + "." + String(number),
                                                  &token, .main) { [weak self] _ in
                Task { @MainActor in self?.signals.insert(number) }
            }
            precondition(status == 0)
            tokens.append(token)
        }
    }

    private func wait(_ number: Int) async throws {
        let deadline = ContinuousClock.now + .seconds(40)
        while signals.remove(number) == nil {
            precondition(ContinuousClock.now < deadline, "The list driver did not advance")
            try await Task.sleep(for: .milliseconds(50))
        }
        notify_cancel(tokens[number - 1])
    }

    // A and B share a view in this stress test. Neither is saved in AppStore.
    func didLoad(_ line: String, read: @escaping @MainActor () async -> Void) async {
        guard command == line, step == 1 else { return }
        do {
            if scenario.hasSuffix("Account") {
                try await wait(1)
                let late = Task { await read() }
                try await wait(2)
                precondition(step == 2)
                host = Host(name: "Fixture B", hostname: "fixture-b.invalid", username: "fixture")
                await read()
                precondition(step == 3)
                UITestMode.recordListStage(scenario + "-b-error")
                await late.value
                UITestMode.recordListStage(scenario + "-late")
            } else {
                try await wait(2)
                step = 2
                await read()
            }
        } catch {
            // The UI driver fails if a required stage never arrives.
            return
        }
    }

    private func review(_ line: String) -> String {
        precondition(!replies.isEmpty)
        let key = replies.removeFirst()
        let mark = key == "saved" || key == "rejected"
        precondition(line == (mark ? ListScenarioInputs.mark : command), "Unexpected review command")
        trace += mark ? "-mark" : "-list"
        UITestMode.recordListStage(scenario + trace)
        guard let reply = ListScenarioInputs.reply(key) else { preconditionFailure("Unknown review reply") }
        return reply
    }

    func output(for line: String, to mac: Host) async throws -> String {
        precondition(mac.id == host.id)
        if scenario.hasPrefix("review") { return review(line) }
        // The archive push can load its parent Jobs page first.
        if command == "archived-jobs", line == "jobs", let parent = Self.reply(named: "JobsEmpty") {
            return parent
        }
        guard line == command, !replies.isEmpty else { preconditionFailure("Unexpected list request") }
        let key = replies.removeFirst()
        guard let output = Self.reply(named: key) ?? ListScenarioInputs.reply(key) else {
            preconditionFailure("Unexpected Assistant request in a list fixture")
        }
        if scenario.hasSuffix("Account") {
            step += 1
            precondition((mac.id == FakeAgentTransport.mac.id) == (step < 3))
            if step == 2 {
                UITestMode.recordListStage(scenario + "-a-pending")
                try await wait(3)
            }
        } else if !tokens.isEmpty {
            precondition(step == 0 || step == 2)
            step += 1
            UITestMode.heldListRead(step == 1 ? 1 : 2)
            try await wait(step)
        }
        return output
    }
}
#endif

#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
extension ListReadFixture {
    static func reply(named name: String) -> String? {
        switch name {
        case "InitialFailure":
            return #"{"error":"Synthetic initial read failure.","ok":false}"#
        case "RefreshFailure":
            return #"{"error":"Synthetic refresh read failure.","ok":false}"#
        case "JobsEmpty":
            return #"{"jobs":[],"ok":true}"#
        case "JobsFilledA":
            return #"{"jobs":[{"id":1104,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"approved","task":"Fixture starting job","tier":"own","updated_at":"2026-12-13T12:00:00Z"},{"id":1103,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"started","task":"Fixture running job","tier":"own","updated_at":"2026-12-13T12:00:00Z"},{"id":1102,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"failed","task":"Fixture failed job","tier":"own","updated_at":"2026-12-13T12:00:00Z"},{"id":1101,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"finished","task":"Fixture finished job","tier":"own","updated_at":"2026-12-13T12:00:00Z"}],"ok":true}"#
        case "ArchivedJobsEmpty":
            return #"{"jobs":[],"ok":true}"#
        case "ArchivedJobsFilledA":
            return #"{"jobs":[{"archived_at":"2026-12-13T13:00:00Z","id":2102,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"failed","task":"Fixture archived failure","tier":"own","updated_at":"2026-12-13T12:00:00Z"},{"archived_at":"2026-12-13T13:00:00Z","id":2101,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"finished","task":"Fixture archived completion","tier":"own","updated_at":"2026-12-13T12:00:00Z"}],"ok":true}"#
        case "DraftsEmpty":
            return #"{"drafts":[],"ok":true}"#
        case "DraftsFilledA":
            return #"{"drafts":[{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","id":3101,"kind":"draft_reply","reason":"Synthetic example","sender":"Sender <sender@example.invalid>","subject":"Fixture reply","urgent":false}],"ok":true}"#
        case "DraftsAllReviewed":
            return #"{"drafts":[{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","event":{"end":"2026-12-14T15:30:00Z","start":"2026-12-14T15:00:00Z","title":"Fixture meeting"},"id":3203,"kind":"propose_event","reason":"Synthetic example","review":{"class_ok":1,"note":"Synthetic review.","verdict":"good"},"sender":"Sender <sender@example.invalid>","subject":"Fixture invitation","urgent":true},{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","id":3202,"kind":"draft_reply","reason":"Synthetic example","review":{"class_ok":1,"note":"Synthetic review.","verdict":"good"},"sender":"Sender <sender@example.invalid>","subject":"Fixture reply with a long subject for checking line wrapping at larger text sizes","urgent":false},{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","id":3201,"kind":"draft_reply","reason":"Synthetic example","review":{"class_ok":1,"note":"Synthetic review.","verdict":"good"},"sender":"Sender <sender@example.invalid>","subject":"Fixture reviewed reply","urgent":false}],"ok":true}"#
        default:
            return nil
        }
    }
}
#endif
