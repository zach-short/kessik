#if DEBUG && KESSIK_HOME
import SwiftUI

/// Real views with local state only. Never hand a preview to an outbox or a worker.
struct DesignGallery: View {
    @Environment(ChatProfiles.self) private var profiles
    @State private var tone: ChatTone = .teal
    @State private var appearance = AppAppearance.system
    @State private var large = false
    @State private var draft = ""
    @State private var sampleReply: String?
    @State private var selected: TaskItem?
    @State private var load = Load.error
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var size

    private enum Load: String, CaseIterable {
        case loading = "Loading", empty = "Empty", error = "Error", ready = "Loaded"
    }

    private var colors: ColorScheme {
        switch appearance {
        case .light: .light
        case .dark: .dark
        case .system: scheme
        }
    }

    var body: some View {
        CalmPage("Design gallery") {
            CalmFootnote("Preview only. Messages, task actions and settings stay on this page.")
            controls
            VStack(alignment: .leading, spacing: QuietStyle.replyGap) {
                HStack(spacing: Theme.Space.s) {
                    AgentMark(style: profiles.profile().style, state: .idle, size: 26,
                              colorOverride: tone.color, isActive: false)
                        .accessibilityHidden(true)
                    Text("Kessik").font(QuietStyle.identity)
                }
                .accessibilityAddTraits(.isHeader)
                Bubble(text: "What did you finish overnight?", mine: true)
                Bubble(text: "The sidebar stays in place. I am checking the chat box at larger text sizes.", mine: false)
                TaskLineList(items: examples) { item in
                    selected = selected?.id == item.id ? nil : item
                }
                if let selected {
                    Text(verbatim: selected.workerUpdate ?? selected.title)
                        .font(.appBody)
                }
                if let sampleReply { Bubble(text: sampleReply, mine: true) }
                PillComposer(text: $draft, prompt: "Try a message", quiet: true) { sampleReply = $0 }
            }
            .dynamicTypeSize(large ? .accessibility2 : size)
            Text("Page states").font(.appHeadline).accessibilityAddTraits(.isHeader)
            CalmCard {
                CalmPickerRow("Page state", selection: $load) {
                    ForEach(Load.allCases, id: \.self) { state in Text(state.rawValue).tag(state) }
                }
            }
            pageSample.dynamicTypeSize(large ? .accessibility2 : size)
        }
        .environment(\.colorScheme, colors)
        .environment(\.channelAccent, tone.color)
        .tint(QuietStyle.accent(tone.color))
        .scrollDismissesKeyboard(.interactively)
    }

    private var controls: some View {
        CalmCard {
            CalmPickerRow("Appearance", selection: $appearance) {
                ForEach(AppAppearance.allCases) { mode in Text(mode.label).tag(mode) }
            }
            CalmPickerRow("Profile color", selection: $tone) {
                ForEach(ChatTone.allCases, id: \.self) { option in
                    Text(option.rawValue.capitalized).tag(option)
                }
            }
            CalmRow { Toggle("Larger preview text", isOn: $large) }
        }
    }

    @ViewBuilder private var pageSample: some View {
        switch load {
        case .loading: CalmState(.loading("Checking tasks..."))
        case .empty: CalmState(.empty("No open tasks.", nil))
        case .error:
            CalmState(.error("The Mac did not answer. Your draft is safe.",
                             CalmAction("Try again") { load = .ready }))
        case .ready:
            CalmCard { CalmRow { Label("Tasks are up to date.", systemImage: "checkmark.circle") } }
        }
    }

    private var examples: [TaskItem] {
        let rows: [(String, String, String, String)] = [
            ("finished", "stop", "Sidebar motion", "All 12 simulator checks passed."),
            ("started", "started", "Keep the newest message above the keyboard at larger text sizes", "Eight of 12 checks passed."),
            ("waiting", "needs", "Choose the first action for Sessions", "Should an empty page offer to start a session?"),
            ("waiting", "stop", "Compare two layouts", "The worker stopped. No result has been verified."),
            ("failed", "end", "Record a replay", "The connection failed after 18 seconds. The partial recording is safe."),
            ("finished", "stop", "Review the new list style", "The preview is ready for comparison.")
        ]
        return rows.enumerated().compactMap { i, row in
            let job = Assistant.Job(id: -1-i, session: "", repo: "sample-app", path: "", tier: "", model: "",
                                    task: row.2, status: row.0, lastEvent: row.1, updatedAt: "", archivedAt: nil)
            guard var item = TaskItem(job: job) else { return nil }
            item.workerUpdate = row.3
            if i == 0 {
                item.verified = true
                item.look = TaskLook(state: .done)
            }
            return item
        }
    }
}
#endif
