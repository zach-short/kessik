import SwiftUI

struct OpenClickTest: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "clicks")
        } label: {
            Label("Click test", systemImage: "square.grid.3x3")
        }.keyboardShortcut("b", modifiers: [.command, .shift])
    }
}

struct ClickWindow: View {
    @StateObject private var meter: ClickTest

    init(meter: ClickTest? = nil) {
        _meter = StateObject(wrappedValue: meter ?? ClickTest())
    }
    private let coral = Color(red: 1, green: 0.55, blue: 0.46)

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Rectangle().fill(coral).frame(width: 4, height: 19)
                Text("60 SECONDS   /   CLICKS").font(.system(.headline, design: .monospaced))
                Spacer()
                Label("No cloud calls", systemImage: "lock").foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 22) {
                ForEach(ClickMode.allCases, id: \.self) { mode in
                    column(mode)
                }
            }
            Divider()
            HStack {
                Text(meter.message)
                Spacer()
                if meter.active != nil {
                    Button("Stop") { meter.stop() }.keyboardShortcut(.cancelAction)
                }
            }.frame(height: 26)
            Text("Demo reference only     /     ChatGPT 12     /     Skydive Default 210     /     Fastest 322 hits in 60 seconds")
                .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
        }.padding(28)
        .background(Color(red: 0.045, green: 0.055, blue: 0.075))
        .preferredColorScheme(.dark)
        .frame(width: 1060)
        .onDisappear { meter.stop() }
    }

    private func column(_ mode: ClickMode) -> some View {
        let stats = meter.scores[mode]
        let active = meter.active == mode
        let done = stats != nil && !active
        return VStack(spacing: 14) {
            Text(mode.rawValue).font(.title2.weight(.semibold))
            ZStack {
                BoardHost(view: meter.board(mode))
                if !active {
                    VStack(spacing: 10) {
                        Image(systemName: done ? "flag.checkered" : "cursorarrow.click")
                            .font(.system(size: 36)).foregroundStyle(done ? .white : coral)
                        if done {
                            Text("Time is up").font(.headline)
                            Text("\(stats?.hits ?? 0)").font(.system(size: 72, weight: .semibold, design: .rounded))
                            Text("Hits per minute")
                        } else {
                            Text(mode == .manual ? "Click the blue square" :
                                    mode == .model ? "Ask Qwen for each target" : "Let Qwen choose one rule")
                                .font(.headline)
                            Text(mode == .manual ? "Use your mouse or trackpad." : "Send grid colors to your mini.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(done ? Color(red: 0.12, green: 0.23, blue: 0.41) : Color.black.opacity(0.82))
                }
            }.frame(width: 320, height: 320)
            HStack {
                stat("Time", active ? "\(meter.remaining)s" : done ? "60s" : "0s")
                stat("Hits", "\(stats?.hits ?? 0)")
                stat("Misses", "\(stats?.misses ?? 0)")
                stat("Mean", stats?.hits ?? 0 > 0 ? "\(stats!.average) ms" : "n/a")
            }
            Button(active ? "Running" : done ? "Run again" : "Start") { meter.start(mode) }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(coral)
                .disabled(meter.active != nil)
        }.frame(width: 320)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit())
        }.frame(maxWidth: .infinity)
    }
}

private struct BoardHost: NSViewRepresentable {
    let view: ClickBoard
    func makeNSView(context: Context) -> ClickBoard { view }
    func updateNSView(_ nsView: ClickBoard, context: Context) {}
}
