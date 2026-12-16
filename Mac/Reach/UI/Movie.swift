import AppKit
import AVFoundation
import ScreenCaptureKit

/// Own exactly one capture and never substitute a display or another window.
@MainActor
final class Movie: NSObject, SCRecordingOutputDelegate, SCStreamDelegate {
    let url: URL
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var started = false
    private var receivedVideo = false
    private var stopping = false
    private var ended = false
    private let event: (State) -> Void
    enum State { case running, finished, failed }

    init(url: URL, event: @escaping (State) -> Void) {
        self.url = url
        self.event = event
    }

    func begin(_ filter: SCContentFilter, ownSize: CGSize? = nil) {
        guard !stopping, !ended, stream == nil else { return }
        let config = SCStreamConfiguration()
        // An offscreen panel can have an empty filter rect. Only its owner knows its full size.
        let size = ownSize ?? filter.contentRect.size
        #if CHECK
        print("recording area", size, filter.pointPixelScale)
        #endif
        guard size.width >= 16, size.height >= 16,
              !FileManager.default.fileExists(atPath: url.path) else { finish(.failed); return }
        let scale = min(CGFloat(filter.pointPixelScale), 3840 / size.width, 2160 / size.height)
        config.width = Int(size.width * scale / 2) * 2
        config.height = Int(size.height * scale / 2) * 2
        config.capturesAudio = false
        config.captureMicrophone = false
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        let file = SCRecordingOutputConfiguration()
        file.outputURL = url
        file.outputFileType = .mp4
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        let output = SCRecordingOutput(configuration: file, delegate: self)
        self.stream = stream
        self.output = output
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try stream.addRecordingOutput(output)
        } catch { fail(error); return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, !self.receivedVideo else { return }
            self.stop()
        }
        Task {
            guard !stopping else { finish(.failed); return }
            do {
                try await stream.startCapture()
                started = true
                if stopping { try await stream.stopCapture() }
            } catch { fail(error) }
        }
    }

    func stop() {
        guard !stopping, !ended else { return }
        stopping = true
        if let stream, let output {
            try? stream.removeRecordingOutput(output)
            if started { Task { try? await stream.stopCapture() } }
        }
        Task {
            try? await Task.sleep(for: .seconds(5))
            if !ended { finish(.failed) }
        }
    }

    private func fail(_ error: Error) {
        #if CHECK
        print("recording error", (error as NSError).domain, (error as NSError).code)
        #endif
        finish(.failed)
    }

    private func finish(_ result: State) {
        guard !ended else { return }
        ended = true
        if !stopping, let stream { Task { try? await stream.stopCapture() } }
        stream = nil
        output = nil
        event(result)
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            receivedVideo = true
            if !ended && !stopping { event(.running) }
        }
    }
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            let asset = AVURLAsset(url: url)
            guard let duration = try? await asset.load(.duration), duration.seconds > 0,
                  let tracks = try? await asset.loadTracks(withMediaType: .video), tracks.count == 1,
                  let audio = try? await asset.loadTracks(withMediaType: .audio), audio.isEmpty else {
                finish(.failed)
                return
            }
            finish(.finished)
        }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in fail(error) }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in fail(error) }
    }
}
