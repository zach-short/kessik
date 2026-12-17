import AVFoundation
import Speech
import SwiftUI

@MainActor
final class Voice: ObservableObject {
    @Published private(set) var active = false
    @Published private(set) var listening = false
    @Published var notice: String?
    private(set) var updating = false
    @Published private(set) var proposal: String?
    var onPartial: ((String) -> Void)?
    var onCommit: ((String) -> Void)?
    var onCancelSpeculative: (() -> Void)?
    var partialDebounce: Duration = .milliseconds(220)
    var silenceTimeout: Duration = .milliseconds(1200)
    private var preview: Task<Void, Never>?
    private var partialTask: Task<Void, Never>?
    private var silenceTask: Task<Void, Never>?
    private var session = UUID()
    private var expectedInput: String?
    private var scripted = false
    private var startOriginal = ""
    private var startGeneration = UUID()

    // A transcript can only produce a label. No calls to Desk.submit, capture, or a helper.
    static func interpretation(_ text: String, desk: Desk) -> String? {
        guard !text.trimmed.isEmpty, text.utf8.count <= 512,
              !Conversation.movieRequest(text.key), !RequestMemory.interrupt(text),
              desk.project.sources.values.allSatisfy({ $0.lines.count <= 80 }) else { return nil }
        var copy = desk.turn
        var memory = desk.pausedRequest
        memory.ask(text, in: &copy)
        if !copy.choices.isEmpty { return "Check the choices after Return." }
        if let missing = copy.missingSource { return "Needs a " + missing.rawValue + " snapshot." }
        guard let answer = copy.answer, answer.literal == nil else { return nil }
        let subject = answer.section ?? answer.failure ?? ""
        let purpose = answer.destination.map { "Draft for " + $0 } ?? "Explain"
        return purpose + (subject.isEmpty ? "" : " / " + String(subject.prefix(88)))
    }

    private func revise(_ text: String, desk: Desk) {
        if let expected = expectedInput, desk.input != expected {
            // The person manually edited the text field; late speech must never overwrite it.
            cancelForManualEdit()
            return
        }
        preview?.cancel()
        partialTask?.cancel()
        silenceTask?.cancel()
        proposal = nil
        expectedInput = text
        updating = true
        desk.input = text
        updating = false
        let id = session
        let generation = desk.generation
        let isScripted = scripted
        preview = Task { [weak self, weak desk] in
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, let self, let desk, session == id, listening, focused(),
                  (isScripted || Voice.authorized()), desk.input == text, desk.generation == generation else { return }
            proposal = Self.interpretation(text, desk: desk)
        }
        let debounce = partialDebounce
        partialTask = Task { [weak self, weak desk] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self, let desk, session == id, listening, focused(),
                  (isScripted || Voice.authorized()), desk.input == text, desk.generation == generation else { return }
            onPartial?(text)
        }
        let silence = silenceTimeout
        silenceTask = Task { [weak self, weak desk] in
            try? await Task.sleep(for: silence)
            guard !Task.isCancelled, let self, let desk, session == id, listening, focused(),
                  (isScripted || Voice.authorized()), desk.input == text, desk.generation == generation,
                  !text.trimmed.isEmpty else { return }
            commitCurrent(desk: desk)
        }
    }

    private func commitCurrent(desk: Desk) {
        if let expected = expectedInput, desk.input != expected {
            cancelForManualEdit()
            return
        }
        let finalText = desk.input.trimmed
        stop()
        if !finalText.isEmpty {
            onCommit?(finalText)
        }
    }

    func cancelForManualEdit() {
        stop()
        onCancelSpeculative?()
    }

    func finishAndCommit(_ desk: Desk) -> String? {
        if let expected = expectedInput, desk.input != expected {
            cancelForManualEdit()
            return nil
        }
        let finalText = desk.input.trimmed
        stop()
        return finalText.isEmpty ? nil : finalText
    }

    /// Scripted partial injection for deterministic tests without mic/speech prompts.
    func startScripted(_ desk: Desk) {
        stop()
        guard focused(), desk.movie == nil, !desk.busy, desk.selection == nil, desk.pendingSnapshot == nil else { return }
        active = true
        listening = true
        scripted = true
        startOriginal = desk.input
        expectedInput = desk.input
        startGeneration = desk.generation
    }

    func receivePartial(_ words: String, isFinal: Bool = false, desk: Desk) {
        guard active, listening, scripted, focused(), desk.generation == startGeneration else { return }
        if let expected = expectedInput, desk.input != expected {
            cancelForManualEdit()
            return
        }
        let combined = startOriginal.isEmpty ? words : startOriginal + " " + words
        if !words.isEmpty {
            revise(combined, desk: desk)
        }
        if isFinal, active {
            commitCurrent(desk: desk)
        }
    }

    private var monitor: Task<Void, Never>?
    nonisolated static func authorized() -> Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized &&
            SFSpeechRecognizer.authorizationStatus() == .authorized
    }
    private var engine: AVAudioEngine?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?

    func stop(_ reason: String? = nil) {
        preview?.cancel()
        preview = nil
        partialTask?.cancel()
        partialTask = nil
        silenceTask?.cancel()
        silenceTask = nil
        proposal = nil
        monitor?.cancel()
        monitor = nil
        session = UUID()
        expectedInput = nil
        scripted = false
        active = false
        listening = false
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        task?.cancel()
        task = nil
        recognizer = nil
        notice = reason
    }

    var focused: () -> Bool = { false }
    var microphoneAccess: () async -> Bool = { await AVCaptureDevice.requestAccess(for: .audio) }
    var speechAccess: () async -> Bool = {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    func start(_ desk: Desk) {
        stop()
        guard focused(), desk.movie == nil, !desk.busy, desk.selection == nil, desk.pendingSnapshot == nil else {
            notice = "Select the bar and stop other capture before dictating."
            return
        }
        desk.coolDown()
        desk.cancelReview()
        active = true
        let id = session
        let original = desk.input
        let generation = desk.generation
        startOriginal = original
        expectedInput = original
        startGeneration = generation
        scripted = false
        Task { [self, desk] in
            @MainActor func current() -> Bool {
                guard session == id else { return false }
                guard focused(), desk.generation == generation, desk.input == original else {
                    stop()
                    return false
                }
                return true
            }
            guard current() else { return }
            let mic = await microphoneAccess()
            guard current() else { return }
            guard mic else {
                stop("Microphone unavailable. Check Reach in Privacy & Security or type a request.")
                return
            }
            let authorized = await speechAccess()
            guard current() else { return }
            guard authorized else {
                stop("Speech recognition unavailable. Check Privacy & Security or type a request.")
                return
            }
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                  SFSpeechRecognizer.authorizationStatus() == .authorized else { stop(); return }
            guard let speech = SFSpeechRecognizer(), speech.supportsOnDeviceRecognition, speech.isAvailable else {
                stop("On-device speech is unavailable for this language. Type a request.")
                return
            }
            guard desk.generation == generation, desk.input == original else { stop(); return }
            let audio = AVAudioEngine()
            let node = audio.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else {
                stop("Connect a microphone or type a request.")
                return
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            engine = audio
            recognizer = speech
            node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                guard Voice.authorized() else { return }
                request.append(buffer)
            }
            task = speech.recognitionTask(with: request) { [weak self, weak desk] result, error in
                let words = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor in
                    guard let self, self.session == id, let desk else { return }
                    guard self.focused(), desk.generation == generation,
                          AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                          SFSpeechRecognizer.authorizationStatus() == .authorized else { self.stop(); return }
                    if let words, !words.isEmpty {
                        self.revise(original.isEmpty ? words : original + " " + words, desk: desk)
                    }
                    if failed {
                        self.stop("Speech stopped. Check your draft.")
                        self.onCancelSpeculative?()
                    } else if final, self.active {
                        self.commitCurrent(desk: desk)
                    }
                }
            }
            do {
                guard current() else { return }
                try audio.start()
                listening = true
                monitor = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(100))
                        guard !Task.isCancelled, let self, self.session == id else { return }
                        guard self.focused(), Voice.authorized(), self.engine?.isRunning == true else {
                            self.stop("Dictation stopped. Check the sound input and permissions.")
                            return
                        }
                    }
                }
            } catch { stop("Could not start the microphone. Check the sound input.") }
        }
    }
}
