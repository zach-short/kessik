// Drives the bar's OperatorClient against the testbed backend, with no bar clicks.
// Checks the Swift link: request, state stream, target, verified result, and Stop.
import AppKit

@main
struct ClientCheck {
    @MainActor static func main() async {
        let op = OperatorClient(backend: "testbed", model: "sonnet")
        op.prepare()
        try? await Task.sleep(for: .seconds(4))
        var phases: [String] = []
        let start = Date()
        op.ask("open the project plan")
        var last = op.phase
        while Date().timeIntervalSince(start) < 40 {
            if op.phase != last { phases.append(op.phase.rawValue); last = op.phase }
            if [.done, .stopped, .waiting].contains(op.phase) && !phases.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        print("phases", phases.joined(separator: ">"), "target", op.target, "verified", op.verified as Any, "detail", op.detail,
              "seconds", String(format: "%.2f", Date().timeIntervalSince(start)))
        let ok1 = op.phase == .done && op.verified == true && op.target.contains("testbed")
        op.ask("open the Invoices file in Finance")
        try? await Task.sleep(for: .milliseconds(300))
        op.stop()
        try? await Task.sleep(for: .seconds(4))
        print("after stop", op.phase.rawValue)
        let ok2 = op.phase == .stopped
        op.shutdown()
        print(ok1 && ok2 ? "CLIENT CHECK PASS" : "CLIENT CHECK FAIL")
        exit(ok1 && ok2 ? 0 : 1)
    }
}
