// Deterministic Swift unit check for Voice partial debounce, silence commit,
// Return commit, late-speech-after-manual-edit protection, and OperatorClient goal state.
import SwiftUI

@main @MainActor
struct VoiceSpecCheck {
    static func expect(_ ok: Bool, _ label: String) {
        if !ok {
            print("VOICE SPEC CHECK FAIL:", label)
            exit(1)
        }
    }

    static func main() async {
        // 1. Timed partials -> debounced onPartial -> auto-commit on silence timeout.
        do {
            let desk = Desk()
            let voice = desk.voice
            voice.focused = { true }
            voice.partialDebounce = .milliseconds(40)
            voice.silenceTimeout = .milliseconds(160)
            var partials: [String] = []
            var commits: [String] = []
            var cancels = 0
            voice.onPartial = { partials.append($0) }
            voice.onCommit = { commits.append($0) }
            voice.onCancelSpeculative = { cancels += 1 }

            voice.startScripted(desk)
            voice.receivePartial("open the", desk: desk)
            try? await Task.sleep(for: .milliseconds(70))
            voice.receivePartial("open the budget", desk: desk)
            try? await Task.sleep(for: .milliseconds(70))
            voice.receivePartial("open the budget sheet", desk: desk)
            // Wait past silence timeout.
            try? await Task.sleep(for: .milliseconds(240))

            expect(partials == ["open the", "open the budget", "open the budget sheet"], "partials \(partials)")
            expect(commits == ["open the budget sheet"], "silence commit \(commits)")
            expect(!voice.active && !voice.listening, "voice stopped after silence commit")
            expect(cancels == 0, "no cancel on clean commit")
            print("PASS voice_silence_commit partials=\(partials.count) commits=\(commits)")
        }

        // 2. Return commit (finishAndCommit) ends dictation immediately before silence timeout.
        do {
            let desk = Desk()
            let voice = desk.voice
            voice.focused = { true }
            voice.partialDebounce = .milliseconds(40)
            voice.silenceTimeout = .milliseconds(500)
            var commits: [String] = []
            voice.onCommit = { commits.append($0) }

            voice.startScripted(desk)
            voice.receivePartial("open the budget sheet", desk: desk)
            try? await Task.sleep(for: .milliseconds(60))
            let spoken = voice.finishAndCommit(desk)
            expect(spoken == "open the budget sheet", "Return commit text \(String(describing: spoken))")
            expect(!voice.active, "voice stopped after Return commit")
            try? await Task.sleep(for: .milliseconds(600))
            expect(commits.isEmpty, "silence timer canceled after Return commit")
            print("PASS voice_return_commit")
        }

        // 3. Manual edit stops voice, cancels speculative plan, and blocks late speech from overwriting.
        do {
            let desk = Desk()
            let voice = desk.voice
            voice.focused = { true }
            voice.partialDebounce = .milliseconds(40)
            voice.silenceTimeout = .milliseconds(160)
            var commits: [String] = []
            var cancels = 0
            voice.onCommit = { commits.append($0) }
            voice.onCancelSpeculative = { cancels += 1 }

            voice.startScripted(desk)
            voice.receivePartial("open the budget", desk: desk)
            expect(desk.input == "open the budget", "initial partial in input")

            // Person manually edits the text field.
            desk.input = "open the quarterly plan"
            voice.cancelForManualEdit()
            expect(!voice.active, "voice stopped after manual edit")
            expect(cancels == 1, "speculative canceled after manual edit")

            // Late speech arrives after the manual edit.
            voice.receivePartial("open the budget sheet", isFinal: true, desk: desk)
            try? await Task.sleep(for: .milliseconds(220))
            expect(desk.input == "open the quarterly plan", "manual edit preserved: \(desk.input)")
            expect(commits.isEmpty, "late speech must not commit after manual edit")
            print("PASS voice_manual_edit_blocks_late_speech")
        }

        // 4. OperatorClient speculative goal / discard / commit / done transitions.
        do {
            let op = OperatorClient(backend: "off")
            op.apply([
                "event": "state",
                "state": "listening",
                "speculative": true,
                "partial": "open the budget",
                "goal": "Opening Finance folder for the budget.",
                "target": ["computer": "this Mac", "app": "Reach testbed window", "window": "Files"],
            ])
            expect(op.phase == .listening, "listening phase")
            expect(op.speculative, "speculative flag")
            expect(!op.busy, "listening is not busy")
            expect(op.goal == "Opening Finance folder for the budget.", "interpreted goal shown")
            expect(op.target == "this Mac / Reach testbed window / Files", "target formatted")

            op.apply(["event": "speculative_discarded", "old_text": "open the budget", "new_text": "open the budget actually the project plan"])
            expect(op.goal.isEmpty && !op.speculative, "discard clears stale goal")

            op.apply([
                "event": "state",
                "state": "listening",
                "speculative": true,
                "goal": "Opening Planning folder for Project Plan.",
            ])
            expect(op.goal == "Opening Planning folder for Project Plan.", "updated goal after change of mind")

            op.apply(["event": "state", "state": "acting", "speculative": false, "say": "Opening Planning folder."])
            expect(op.phase == .acting && !op.speculative && op.busy, "acting after commit")

            op.apply(["event": "state", "state": "done", "verified": true, "detail": "Verified: title_contains=Project Plan"])
            expect(op.phase == .done && op.verified == true && op.goal.isEmpty, "done verified")
            print("PASS operator_client_speculative_states")
        }

        print("VOICE SPEC CHECK PASS")
        exit(0)
    }
}
