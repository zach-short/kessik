import SwiftUI
import AppKit

struct OpenWindowSearch: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "window-search")
        } label: {
            Label("Find in a window", systemImage: "viewfinder")
        }
        .keyboardShortcut("f", modifiers: [.command, .shift])
    }
}

struct FindWindow: View {
    @StateObject private var session: FindSession
    @State private var reviewing = false
    @FocusState private var editing: Bool
    @Environment(\.dismiss) private var dismiss

    init(session: FindSession? = nil) {
        _session = StateObject(wrappedValue: session ?? FindSession())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find text in this image", text: $session.query)
                    .font(.title3).textFieldStyle(.plain).focused($editing)
                    .onSubmit { session.move(1) }
                    .disableAutocorrection(true)
                if !session.query.isEmpty {
                    Button { session.query = ""; editing = true } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
                if !session.hits.isEmpty {
                    Text("\(session.selection + 1) of \(session.hits.count)").monospacedDigit()
                    HStack(spacing: 4) {
                        Button { session.move(-1) } label: { Image(systemName: "chevron.up") }
                            .help("Previous match (Shift-Command-G)")
                            .accessibilityLabel("Previous match")
                        Button { session.move(1) } label: { Image(systemName: "chevron.down") }
                            .help("Next match (Command-G)").accessibilityLabel("Next match")
                    }.fixedSize()
                }
                if session.phase != .empty {
                    if session.phase == .reading || session.phase == .capturing || session.phase == .choosing {
                        Button("Stop") { session.clear() }
                    } else {
                        Button("Choose window") { session.choose() }.keyboardShortcut("o")
                        Button("Clear image") { session.clear() }
                    }
                }
            }.padding(16)
            Divider()
            ZStack {
                Color.black.opacity(0.14)
                if let snapshot = session.snapshot {
                    MarkedImage(snapshot: snapshot, hits: session.hits, selection: session.selection, move: session.move)
                        .padding(16).accessibilityLabel("Window snapshot")
                } else if session.phase == .empty {
                    VStack(spacing: 14) {
                        Image(systemName: "viewfinder").font(.system(size: 36)).foregroundStyle(.secondary)
                        Text("Find text on your screen").font(.title.weight(.medium))
                        Text("Kessik reads one snapshot on this Mac.\nType a phrase to find it and copy the matching line.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary).lineSpacing(3)
                        HStack(spacing: 10) {
                            Button("Choose window") { session.choose() }
                                .buttonStyle(.borderedProminent).keyboardShortcut("o")
                            Button("Try sample") { sample() }
                        }.controlSize(.large).padding(.top, 6)
                    }
                }
                if case .failed(let message) = session.phase {
                    VStack(spacing: 12) {
                        Text(message)
                        Button("Try again") { session.choose() }
                    }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            if session.phase == .ready {
                HStack {
                    if session.asking {
                        ProgressView().controlSize(.small)
                        Text("Asking the mini")
                        Spacer()
                        Button("Stop") { session.stopMini() }
                    } else {
                        Text(session.feedback.isEmpty ? "Need help finding a control?" : session.feedback)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Ask mini") { reviewing = true }.disabled(!session.canAsk)
                    }
                }.padding(.horizontal, 18).frame(height: 42)
            }
            Divider()
            HStack(spacing: 12) {
                switch session.phase {
                case .empty: Label("Search stays on this Mac. Ask mini sends text only after review.", systemImage: "lock")
                case .choosing: Text("Choose one window in the Mac picker.")
                case .reading, .capturing:
                    ProgressView().controlSize(.small)
                    Text(session.phase == .reading ? "Reading text on this Mac" : "Taking one snapshot")
                case .ready:
                    if let line = session.current {
                        Text(line.text).fontWeight(.medium).lineLimit(2).help(line.text)
                        Spacer()
                        Button("Copy line") { session.copyLine() }.keyboardShortcut("c", modifiers: [.command, .shift])
                            .buttonStyle(.borderedProminent)
                    } else {
                        Text(session.query.isEmpty ? "Type a word or phrase from this image." : "No match. Try a shorter phrase.")
                        Spacer()
                    }
                case .failed: Text("Search unavailable")
                }
                if session.current == nil && session.phase != .ready { Spacer() }
                if session.snapshot != nil {
                    Label("Local snapshot", systemImage: "lock").foregroundStyle(.secondary)
                        .help("Search uses no chat allowance.")
                }
            }.padding(.horizontal, 18).frame(height: 56)
        }
        .frame(minWidth: 620, minHeight: 430)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $reviewing) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Ask your Mac mini").font(.title2.bold())
                Text("Qwen will suggest one line. Only the question and text below go to your mini over SSH. Check for private details before sending.")
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.query).fontWeight(.medium).lineLimit(4)
                ScrollView {
                    Text(session.miniLines.map(\.text).joined(separator: "\n"))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Button("Cancel") { reviewing = false }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Send to mini") {
                        reviewing = false
                        session.askMini()
                    }.disabled(!session.canAsk).buttonStyle(.borderedProminent)
                }
            }.padding(22).frame(width: 530, height: 440)
        }
        .onAppear { editing = true }
        .onChange(of: session.phase) { _, phase in
            if phase == .reading || phase == .empty { editing = true }
        }
        .onExitCommand {
            session.clear()
            dismiss()
        }
        .onDisappear { session.clear() }
    }

    private func sample() {
        guard let image = Self.sampleImage() else {
            session.sampleFailed()
            return
        }
        session.load(image)
    }

    static func sampleImage() -> CGImage? {
        let size = NSSize(width: 1090, height: 738)
        let view = NSHostingView(rootView: Desk().frame(width: size.width, height: size.height))
        view.frame = NSRect(origin: .zero, size: size)
        view.appearance = NSAppearance(named: .darkAqua)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.cgImage
    }
}

struct MarkedImage: NSViewRepresentable {
    let snapshot: WindowSnapshot
    let hits: [WindowLine]
    let selection: Int
    let move: (Int) -> Void

    func makeNSView(context: Context) -> Canvas { Canvas() }
    func updateNSView(_ view: Canvas, context: Context) {
        view.state = self
        view.needsDisplay = true
    }

    final class Canvas: NSView {
        var state: MarkedImage?
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
            guard let state, !state.hits.isEmpty,
                  event.charactersIgnoringModifiers?.lowercased() == "g",
                  modifiers == .command || modifiers == [.command, .shift] else {
                return super.performKeyEquivalent(with: event)
            }
            state.move(modifiers.contains(.shift) ? -1 : 1)
            return true
        }

        override func draw(_ dirtyRect: NSRect) {
            guard let state, let context = NSGraphicsContext.current?.cgContext else { return }
            let image = state.snapshot.image
            let width = CGFloat(image.width), height = CGFloat(image.height)
            let ratio = min(bounds.width / width, bounds.height / height)
            let rect = CGRect(x: (bounds.width - width * ratio) / 2, y: (bounds.height - height * ratio) / 2,
                              width: width * ratio, height: height * ratio)
            context.draw(image, in: rect)
            for (i, hit) in state.hits.enumerated() {
                hit.mark(in: context, canvas: rect, current: i == state.selection)
            }
        }
    }
}
