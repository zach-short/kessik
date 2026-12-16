import AppKit
import ScreenCaptureKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class Desk: NSObject, ObservableObject {
    @Published private(set) var turn = Conversation(Project.samples)
    @Published var input = ""
    @Published var busy = false
    @Published var setup = false
    @Published private(set) var handoff: TestHandoff?
    @Published var custom = false
    @Published var message: String?
    @Published var pins: [UUID: [Product: Pin]] = [:]
    @Published var images: [UUID: [Product: Reading]] = [:]
    private(set) var generation = UUID()
    var dismissPanel: (() -> Void)?
    private var job: Task<Void, Never>?
    private var picker: OneWindow?
    @Published private(set) var movie: Movie?
    @Published private(set) var savedVideo: URL?
    @Published private(set) var movieStatus = ""
    private var movieTarget: pid_t?
    private var moviePanel: NSPanel?
    private var movieID: UUID?
    var project: Project { turn.project }
    var pin: Pin? {
        guard let app = turn.show ?? Product.allCases.first(where: { $0.rawValue == turn.answer?.destination }) else { return nil }
        return pins[project.id]?[app]
    }

    func invalidate(keepMovie: Bool = false) {
        if !keepMovie { stopMovie() }
        generation = UUID()
        dismissPanel?()
        dismissPanel = nil
        job?.cancel()
        job = nil
        picker?.end()
        picker = nil
        busy = false
        message = nil
    }

    func openHandoff() {
        guard handoff == nil, !busy, movie == nil, input.isEmpty else { return }
        let session = TestHandoff()
        do {
            try session.start { [weak self] success in
                Task { @MainActor in
                    guard let self else { return }
                    self.handoff = nil
                    if !success { self.message = "Test handoff unavailable. Check the local Chrome and Playwright setup." }
                    else if self.message == Self.opening { self.message = "Test window closed. Local drafts were discarded." }
                }
            }
            handoff = session
            message = Self.opening
        } catch {
            message = "Could not open the local test handoff."
        }
    }

    private static let opening = "Review the test handoff in the isolated Chrome window."

    func stop(_ reason: String = "Stopped. Nothing was sent.") {
        invalidate()
        handoff?.stop()
        turn.stop(reason)
        input = ""
    }

    func select(_ i: Int) {
        stop("Selected " + turn.projects[i].name)
        turn.index = i
    }

    func configure(_ names: [String]) {
        stop()
        pins = [:]
        images = [:]
        custom = !names.isEmpty
        turn = Conversation(custom ? names.map { Project(name: $0) } : Project.samples)
        setup = false
    }

    func submit(_ query: String) {
        let words = query.key.trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
        if Conversation.movieRequest(words) {
            choose(video: true)
            return
        }
        if ["stop recording", "stop screen recording", "stop video"].contains(words) { stop(); return }
        if ["stop", "cancel", "never mind"].contains(words) { stop(); return }
        invalidate(keepMovie: true)
        input = ""
        turn.ask(query)
    }

    func takeNote(_ text: String) {
        invalidate(keepMovie: true)
        input = ""
        turn.takeNote(text)
    }

    func recall(_ index: Int) {
        invalidate(keepMovie: true)
        input = ""
        turn.recall(index)
    }

    func importFile(_ app: Product) {
        stop("Choose a synthetic log or a snapshot.")
        let file = NSOpenPanel()
        file.allowedContentTypes = [.plainText, .png]
        file.allowsMultipleSelection = false
        file.message = "Only disposable text or PNG files for \(project.name) / \(app.rawValue)."
        guard file.runModal() == .OK, let url = file.url else { stop(); return }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size < 12_000_000 else { stop("Choose a smaller file."); return }
        if url.pathExtension.lowercased() == "png" {
            guard let provider = CGDataProvider(url: url as CFURL),
                  let image = CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
                  image.width <= 6000, image.height <= 6000 else { stop("Cannot read this image."); return }
            read(image, app, url.lastPathComponent)
        } else if size <= 150000, let text = try? String(contentsOf: url, encoding: .utf8) {
            install(Source(app: app, title: url.lastPathComponent, lines: text.split(whereSeparator: \.isNewline).map(String.init)))
        } else { stop("Choose a UTF-8 file under 150 KB."); return }
    }

    func choose(video: Bool = false) {
        guard movie == nil else { message = "Stop the current recording first."; return }
        stop(video ? "Select one disposable window to record without sound." : "Select one disposable test window.")
        let id = generation
        busy = true
        picker = OneWindow { [weak self] filter in
            guard let self, generation == id else { return }
            picker?.end()
            picker = nil
            guard let filter, filter.includedWindows.count == 1, let item = filter.includedWindows.first,
                  let owner = item.owningApplication, let app = Product(bundle: owner.bundleIdentifier),
                  video || !app.chat else { stop("Select a supported disposable window."); return }
            if video {
                self.busy = false
                self.startMovie(filter, label: app.rawValue + " / " + String(item.windowID),
                                owner: owner.processID)
                return
            }
            let size = filter.contentRect.size
            let scale = CGFloat(filter.pointPixelScale)
            guard size.width > 0, size.height > 0, size.width * scale <= 6000, size.height * scale <= 6000 else {
                stop("Use a smaller test window."); return
            }
            let config = SCStreamConfiguration()
            config.width = Int(size.width * scale)
            config.height = Int(size.height * scale)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            job = Task {
                let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                guard self.generation == id else { return }
                guard let image else { self.stop("No snapshot available. Use a local test file."); return }
                self.read(image, app, "Window \(item.windowID)")
            }
        }
        picker?.start()
    }

    func recordReach() {
        guard movie == nil, let window = NSApp.mainWindow else { return }
        let number = window.windowNumber
        invalidate()
        message = "Preparing the Reach window."
        let id = generation
        busy = true
        job = Task {
            let windows = try? await SCShareableContent.currentProcess.windows
            guard generation == id else { return }
            busy = false
            let pid = ProcessInfo.processInfo.processIdentifier
            guard let own = windows?.first(where: { Int($0.windowID) == number && $0.owningApplication?.processID == pid }),
                  NSApp.isActive else { stop("Reach window unavailable."); return }
            startMovie(SCContentFilter(desktopIndependentWindow: own), label: "Reach", owner: pid, ownSize: window.frame.size)
        }
    }

    private func startMovie(_ filter: SCContentFilter, label: String, owner: pid_t, ownSize: CGSize? = nil) {
        guard movie == nil else { return }
        let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard foreground == owner || foreground == ProcessInfo.processInfo.processIdentifier else {
            stop("Focus changed. Select the window again.")
            return
        }
        let directory = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Recordings")
        let id = UUID()
        let url = directory.appendingPathComponent("Reach-" + id.uuidString + ".mp4")
        movieID = id
        movieTarget = owner
        movieStatus = "Starting video / " + label
        savedVideo = nil
        movie = Movie(url: url) { [weak self] state in
            guard let self, movieID == id else { return }
            if state == .running {
                message = nil
                movieStatus = "Recording / " + label + " / No audio"
                return
            }
            moviePanel?.orderOut(nil)
            moviePanel = nil
            movie = nil
            movieID = nil
            movieTarget = nil
            movieStatus = ""
            savedVideo = state == .finished ? url : nil
            message = state == .finished ? "Video saved and checked." : "Recording ended without a verified video."
        }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 240, height: 53),
                            styleMask: [.nonactivatingPanel, .titled], backing: .buffered, defer: false)
        panel.title = "Video / " + label
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let button = NSButton(title: "Stop recording", target: self, action: #selector(stopMovie))
        button.frame = NSRect(x: 15, y: 8, width: 210, height: 36)
        panel.contentView?.addSubview(button)
        if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: frame.maxX - panel.frame.width - 18, y: frame.maxY - 18))
        }
        moviePanel = panel
        panel.orderFront(nil)
        movie?.begin(filter, ownSize: ownSize)
    }

    @objc func stopMovie() {
        guard let movie else { return }
        movieStatus = "Finishing video..."
        movie.stop()
    }

    func activated(_ pid: pid_t?) {
        guard let movieTarget else { return }
        if pid != movieTarget && pid != ProcessInfo.processInfo.processIdentifier { stopMovie() }
    }

    // The reader may outlive cancellation. Only the current request can publish.
    func read(_ image: CGImage, _ app: Product, _ title: String,
              decoder: @escaping @Sendable (CGImage) throws -> Reading = { try Reading.decode($0) }) {
        invalidate()
        let id = generation
        busy = true
        message = "Reading \(app.rawValue) / \(title) on this Mac..."
        job = Task {
            let result = await Task.detached(priority: .userInitiated) { try? decoder(image) }.value
            guard id == generation, !Task.isCancelled else { return }
            guard let result else { stop("Could not read this snapshot."); return }
            install(result.source(app, title), result)
        }
    }

    func install(_ source: Source, _ reading: Reading? = nil) {
        guard !source.lines.isEmpty, source.lines.count <= 2000,
              source.lines.allSatisfy({ $0.utf8.count <= 1200 }) else {
            stop("Use a shorter, readable selection."); return
        }
        let i = turn.index
        turn.projects[i].sources[source.app] = source
        images[project.id, default: [:]][source.app] = reading
        stop("Loaded \(source.lines.count) lines from \(source.title).")
    }

    func lostFocus() {
        if picker == nil && (busy || turn.show != nil || !turn.choices.isEmpty) {
            stop("Paused after focus changed. Ask again.")
        }
    }
}

struct Workspace: View {
    @ObservedObject var desk: Desk
    @State private var first = ""
    @State private var second = ""
    @State private var dropping = false
    @FocusState private var writing: Bool
    let pinWindow: () -> Void

    private var proposedNames: [String] {
        [first.trimmed] + second.split(separator: ",").map { String($0).trimmed }
    }

    private var validNames: Bool {
        proposedNames.allSatisfy { !$0.isEmpty && $0.count <= 30 } &&
            Set(proposedNames.map(\.key)).count == proposedNames.count
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 15) {
                Label("Reach", systemImage: "scope").font(.title2.bold())
                Text(desk.custom ? "Test projects" : "Sample projects").foregroundStyle(.secondary)
                ScrollView {
                    projectButtons
                }.frame(height: min(CGFloat(desk.turn.projects.count) * 44, 135))
                Divider()
                ForEach(Product.allCases) { app in
                    VStack(alignment: .leading, spacing: 4) {
                        Button { desk.submit("focus " + app.rawValue) } label: {
                            Label(app.rawValue, systemImage: app.symbol).fontWeight(.medium)
                        }.buttonStyle(.plain).help("Show the pinned test window")
                        if let pin = desk.pins[desk.project.id]?[app] {
                            Text("Pinned / " + pin.title).lineLimit(2).help(pin.title)
                        }
                        if !app.chat {
                            Text(desk.project.sources[app]?.title ?? "No snapshot").foregroundStyle(.secondary).lineLimit(1)
                            if desk.custom { Button("Load file...") { desk.importFile(app) }.controlSize(.small) }
                        }
                    }.font(.callout)
                }
                if desk.custom {
                    Button("Choose window...") { desk.choose() }
                    Button("Pin test window...") { desk.stop(); pinWindow() }
                }
                Spacer()
                Button { desk.openHandoff() } label: {
                    Label(desk.handoff == nil ? "Test handoff" : "Handoff open", systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(.borderedProminent)
                .help("Open the disposable check and guide in offline Chrome")
                .disabled(desk.handoff != nil || desk.busy || desk.movie != nil || !desk.input.isEmpty)
                Button(desk.custom ? "Change projects..." : "Use test files...") {
                    desk.stop()
                    desk.setup = true
                }
            }.padding(20).frame(width: 204).background(.quaternary.opacity(0.45))
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(desk.project.name).font(.title2.weight(.semibold))
                    Spacer()
                    if !desk.turn.notes.isEmpty {
                        Menu("Notes (\(desk.turn.notes.count))") {
                            ForEach(desk.turn.notes.indices.reversed(), id: \.self) { i in
                                Button(String(desk.turn.notes[i].prefix(44))) { desk.recall(i) }
                            }
                        }.fixedSize()
                    }
                    if desk.movie == nil {
                        Menu {
                            Button("Record test window...") { desk.choose(video: true) }
                            Button("Record Reach") { desk.recordReach() }
                        } label: { Label("Record", systemImage: "record.circle") }.fixedSize()
                    }
                    Button { desk.stop() } label: { Label("Stop", systemImage: "stop.circle.fill") }
                        .keyboardShortcut(.cancelAction).help("Cancel and clear the current result (Escape)")
                }
                if desk.movie != nil {
                    Label(desk.movieStatus, systemImage: "record.circle.fill").foregroundStyle(.red)
                } else {
                    HStack {
                        Text(desk.message ?? desk.turn.status).foregroundStyle(.secondary).textSelection(.enabled)
                        if let url = desk.savedVideo {
                            Button("Show video") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        }
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let a = desk.turn.answer {
                            if let destination = a.destination {
                                Label("For \(destination) / Unsent", systemImage: "square.and.pencil").font(.headline)
                            }
                            Text(verbatim: a.body).font(.system(size: 17)).lineSpacing(5).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            if let destination = a.destination {
                                Label("Manual transfer to \(destination)", systemImage: "hand.draw")
                                    .font(.callout.weight(.medium)).padding(8)
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                                    .draggable(a.body)
                                    .disabled(!desk.input.isEmpty)
                                Text("Drag only to an empty test draft. Reach cannot check manual drops.")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                            Divider()
                            HStack {
                                Button("Claude") { desk.submit("Draft for Claude") }
                                Button("ChatGPT") { desk.submit("Draft for ChatGPT") }
                                if a.literal != nil {
                                    Button("Chrome") { desk.submit("enter in Chrome") }
                                } else {
                                    Button("Note line") { desk.submit("note this line") }
                                }
                                if a.detail != nil { Button("Omit detail") { desk.submit("omit detail") } }
                            }
                            if a.failure != nil && a.section == nil {
                                Button("Match in Chrome") { desk.submit("find matching section") }
                            }
                            if a.literal == nil, let app = a.section == nil ? Product.terminal : a.sectionApp,
                               let read = desk.images[desk.project.id]?[app] {
                                Evidence(read: read, match: a.section ?? a.failure ?? "")
                            }
                        } else if !desk.turn.choices.isEmpty {
                            ForEach(desk.turn.choices.indices, id: \.self) { i in
                                Button("\(i+1). " + desk.turn.choices[i]) { desk.submit(String(i+1)) }
                            }
                        } else if desk.turn.show == nil && !desk.busy {
                            Text("Move text between windows").font(.title3.bold())
                            Text("Type a note and click Note, or drop selected text below. Choose where it goes next.")
                                .fixedSize(horizontal: false, vertical: true)
                            suggestion("Note Recheck the export after lunch")
                            Divider()
                            Text("Check a build").font(.headline)
                            suggestion("Which check failed?")
                            suggestion("Find the matching section and draft a question for Claude")
                            suggestion("Prepare a ChatGPT handoff")
                            Text("Use only disposable test windows and synthetic text. Snapshots stay on this Mac.")
                                .foregroundStyle(.secondary).padding(.top, 8)
                        }
                        if let pin = desk.pin {
                            Divider()
                            Text(pin.title).font(.headline)
                            Button("Raise pinned " + pin.app.rawValue) {
                                guard desk.input.isEmpty, desk.pin?.window == pin.window else { return }
                                desk.message = pin.raise()
                            }.disabled(!desk.input.isEmpty)
                        } else if let app = desk.turn.show {
                            Text("Pin a \(app.rawValue) test window first.")
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(3)
                }
                Label("Drop selected test text here to save a note", systemImage: "square.and.arrow.down")
                    .foregroundStyle(dropping ? Color.accentColor : .secondary)
                    .frame(maxWidth: .infinity).padding(9)
                    .background(.quaternary.opacity(dropping ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 9))
                    .dropDestination(for: String.self) { items, _ in
                        guard items.count == 1, let text = items.first, desk.input.isEmpty else { return false }
                        desk.takeNote(text)
                        return true
                    } isTargeted: { dropping = $0 }
                HStack {
                    TextField("Request or note", text: $desk.input)
                        .textFieldStyle(.plain).font(.system(size: 17)).focused($writing)
                        .onSubmit { desk.submit(desk.input) }
                        .onChange(of: desk.input) { _, value in
                            if !value.isEmpty && (desk.busy || desk.dismissPanel != nil) {
                                desk.invalidate()
                                desk.message = "Canceled the pending selection."
                            }
                        }
                    Button("Note") { desk.takeNote(desk.input); writing = true }
                        .disabled(desk.input.trimmed.isEmpty)
                    Button("Ask") { desk.submit(desk.input); writing = true }
                        .buttonStyle(.borderedProminent).disabled(desk.input.trimmed.isEmpty)
                }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }.frame(minWidth: 680, minHeight: 560).background(Color(nsColor: .windowBackgroundColor))
            .onAppear { writing = true }
            .onDisappear { desk.stop() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in desk.lostFocus() }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) {
                desk.activated(($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier)
            }
            .sheet(isPresented: $desk.setup) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Test projects").font(.title2)
                    Text("Starting again clears notes, pins and snapshots. Use short, distinct names.")
                    TextField("Project name", text: $first)
                    TextField("Other projects, separated by commas (optional)", text: $second)
                    HStack {
                        Button("Cancel") { desk.setup = false }
                        Button("Use samples") { desk.configure([]) }
                        Spacer()
                        Button("Start") { desk.configure(proposedNames) }
                            .disabled(!validNames)
                    }
                }.padding(24).frame(width: 420)
            }
    }

    private var projectButtons: some View {
        ForEach(desk.turn.projects.indices, id: \.self) { i in
            Button { desk.select(i) } label: {
                HStack {
                    Label(desk.turn.projects[i].name, systemImage: "folder")
                    Spacer()
                    if i == desk.turn.index { Image(systemName: "checkmark") }
                }.padding(8).contentShape(Rectangle())
                    .background(i == desk.turn.index ? Color.accentColor.opacity(0.15) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain)
        }
    }

    func suggestion(_ text: String) -> some View {
        Button { desk.submit(text) } label: {
            Label(text, systemImage: "arrow.up.right").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }.buttonStyle(.link).font(.body)
    }
}

struct Evidence: View {
    let read: Reading
    let match: String
    var body: some View {
        let image = read.snapshot.image
        Image(decorative: image, scale: 1).resizable().scaledToFit()
            .overlay {
                Canvas { context, size in
                    context.withCGContext { cg in
                        cg.translateBy(x: 0, y: size.height)
                        cg.scaleBy(x: 1, y: -1)
                        for row in read.rows where row.text == match {
                            row.mark(in: cg, canvas: CGRect(origin: .zero, size: size), current: true)
                        }
                    }
                }
            }.accessibilityLabel("Snapshot match: " + match)
    }
}
