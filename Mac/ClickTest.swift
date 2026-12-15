import SwiftUI
import ScreenCaptureKit

enum ClickMode: String, CaseIterable {
    case manual = "Manual", model = "Mini per click", rule = "Mini rule"
    var kind: String { self == .model ? "model" : "rule" }
}

struct ClickScore {
    var times: [Double] = []
    var misses = 0
    var requests = 0
    var average: Int { times.isEmpty ? 0 : Int((times.reduce(0, +) / Double(times.count)).rounded()) }
    var hits: Int { times.count }
}

/// Only the scorer knows the sequence. The agent receives a fresh raster of color samples.
@MainActor final class ClickBoard: NSView {
    private var state: UInt64 = 0
    private var target = -1
    private var shown = 0.0
    var receive: ((Bool, Double) -> Void)?
    var automated = false
    private var dispatching = false
    override var isFlipped: Bool { true }

    func begin() {
        state = 0x1A23F5
        target = -1
        advance()
    }

    func advance() {
        var next = target
        while next == target {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            next = Int(state >> 56)
        }
        target = next
        shown = ProcessInfo.processInfo.systemUptime
        needsDisplay = true
        displayIfNeeded()
    }

    func end() {
        target = -1
        receive = nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let side = bounds.width / 16
        NSColor(srgbRed: 0.37, green: 0.43, blue: 0.55, alpha: 1).setFill()
        bounds.fill()
        for i in 0..<256 {
            let dark = NSColor(srgbRed: 0.09, green: 0.12, blue: 0.18, alpha: 1)
            let blue = NSColor(srgbRed: 0.22, green: 0.63, blue: 1, alpha: 1)
            (i == target ? blue : dark).setFill()
            NSRect(x: CGFloat(i % 16) * side, y: CGFloat(i / 16) * side,
                   width: side, height: side).insetBy(dx: 0.6, dy: 0.6).fill()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard automated == dispatching, target >= 0 else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard bounds.contains(p) else { return }
        let cell = Int(p.x * 16 / bounds.width) + Int(p.y * 16 / bounds.height) * 16
        receive?(cell == target, (ProcessInfo.processInfo.systemUptime - shown) * 1000)
    }

    // Never post a system event. Deliver a native click only to this view.
    func click(_ index: Int) {
        guard automated, (0..<256).contains(index), let window else { return }
        let p = NSPoint(x: (CGFloat(index % 16) + 0.5) * bounds.width / 16,
                        y: (CGFloat(index / 16) + 0.5) * bounds.height / 16)
        guard let event = NSEvent.mouseEvent(with: .leftMouseDown, location: convert(p, to: nil),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
        dispatching = true
        mouseDown(with: event)
        dispatching = false
    }

    func pixels(_ image: CGImage) -> Data? {
        // ScreenCaptureKit includes the title bar. Use the complete window frame
        // for titled windows and the content coordinates for the borderless test.
        guard let window, let content = window.contentView else { return nil }
        let crop: CGRect
        if window.styleMask.contains(.titled) {
            let rect = window.convertToScreen(convert(bounds, to: nil))
            let frame = window.frame
            let sx = CGFloat(image.width) / frame.width
            let sy = CGFloat(image.height) / frame.height
            crop = CGRect(x: (rect.minX - frame.minX) * sx, y: (frame.maxY - rect.maxY) * sy,
                          width: rect.width * sx, height: rect.height * sy)
        } else {
            let rect = convert(bounds, to: content)
            let sx = CGFloat(image.width) / content.bounds.width
            let sy = CGFloat(image.height) / content.bounds.height
            let y = content.isFlipped ? rect.minY : content.bounds.height - rect.maxY
            crop = CGRect(x: rect.minX*sx, y: y*sy, width: rect.width*sx, height: rect.height*sy)
        }
        guard let region = image.cropping(to: crop),
              let ctx = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .none
        ctx.draw(region, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        let rgba = data.assumingMemoryBound(to: UInt8.self)
        var rgb = Data()
        for i in 0..<256 { rgb.append(rgba + 4*i, count: 3) }
        return rgb
    }
}

@MainActor final class ClickTest: ObservableObject {
    let boards = ClickMode.allCases.map { _ in ClickBoard() }
    @Published var scores = [ClickMode: ClickScore]()
    @Published var active: ClickMode?
    @Published var message = "Select a mode. Each run lasts 60 seconds."
    @Published var remaining = 60
    private var link: MiniLink?
    private var task: Task<Void, Never>?
    private var clock: Timer?
    private var started = 0.0
    private var generation = UUID()
    var finished: ((ClickMode, ClickScore, Bool) -> Void)?
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func board(_ mode: ClickMode) -> ClickBoard { boards[ClickMode.allCases.firstIndex(of: mode)!] }

    func start(_ mode: ClickMode) {
        guard active == nil else { return }
        let view = board(mode)
        active = mode
        remaining = 60
        scores[mode] = ClickScore()
        message = "Preparing the grid"
        let id = UUID()
        generation = id
        view.automated = mode != .manual
        view.receive = { [weak self, weak view] hit, time in
            guard let self, self.generation == id, self.now - self.started < 60 else { return }
            if hit {
                self.scores[mode]?.times.append(time)
                view?.advance()
            } else {
                self.scores[mode]?.misses += 1
            }
        }
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let filter = mode == .manual ? nil : try await self.ownWindow(view)
                guard id == self.generation else { return }
                self.message = mode == .manual ? "Click the blue square." : "Only this grid receives clicks."
                self.started = self.now
                view.begin()
                let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.generation == id else { return }
                        let left = 60 - (self.now - self.started)
                        if left <= 0 { self.stop(complete: true) }
                        else if self.remaining != Int(ceil(left)) { self.remaining = Int(ceil(left)) }
                    }
                }
                self.clock = timer
                RunLoop.main.add(timer, forMode: .common)
                if let filter { try await self.play(view, filter: filter, mode: mode, id: id) }
            } catch {
                if self.generation == id { self.stop(reason: "Could not read the test window or reach the mini. Run stopped.") }
            }
        }
    }

    private func ownWindow(_ view: ClickBoard) async throws -> SCContentFilter {
        guard let number = view.window?.windowNumber,
              let own = try await SCShareableContent.currentProcess.windows.first(where: { Int($0.windowID) == number })
        else { throw MiniLink.Failure.unavailable }
        return SCContentFilter(desktopIndependentWindow: own)
    }

    private func play(_ view: ClickBoard, filter: SCContentFilter, mode: ClickMode, id: UUID) async throws {
        let client = MiniLink()
        link = client
        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width)
        config.height = Int(filter.contentRect.height)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let size = view.window?.frame.size
        var previous: Data?
        var lastChange = now
        while generation == id && now - started < 60 {
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            guard generation == id, now - started < 60 else { return }
            guard view.window?.frame.size == size, let rgb = view.pixels(image), now - lastChange < 12 else {
                throw MiniLink.Failure.unavailable
            }
            if rgb == previous { continue }
            let data = try JSONSerialization.data(withJSONObject: ["kind": mode.kind, "pixels": rgb.base64EncodedString()])
            let response = try await client.ask(data)
            guard generation == id, now - started < 60 else { return }
            scores[mode]?.requests = response.requests
            if response.index == -1 { continue }
            guard (0..<256).contains(response.index) else { throw MiniLink.Failure.unavailable }
            let count = scores[mode]?.hits
            view.click(response.index)
            if count != scores[mode]?.hits {
                previous = rgb
                lastChange = now
            }
        }
    }

    func stop(complete: Bool = false, reason: String = "Stopped. Partial results do not count.") {
        guard let mode = active else { return }
        generation = UUID()
        clock?.invalidate()
        clock = nil
        task?.cancel()
        task = nil
        link?.stop()
        link = nil
        board(mode).end()
        let result = scores[mode] ?? ClickScore()
        if !complete { scores[mode] = nil }
        remaining = complete ? 0 : 60
        message = complete ? "Time is up. Only correct clicks count." : reason
        active = nil
        finished?(mode, result, complete)
    }
}
