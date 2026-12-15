import SwiftUI

/// The phone already reads these tasks for the tab badge. No second login or home feed.
enum TideFocus {
    static func pick(_ jobs: [Assistant.Job], mac: UUID?) -> TaskItem? {
        jobs.filter { $0.archivedAt == nil }
            .compactMap { TaskItem(job: $0)?.seen(mac: mac) }
            .filter { $0.look.state != .done }
            .min { a, b in
                if a.look.rank != b.look.rank { return a.look.rank < b.look.rank }
                return (a.date ?? .distantPast) > (b.date ?? .distantPast)
            }
    }

    static var startsAtHome: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn { return SampleFlag.on("-KessikPreviewHome") }
        #endif
        return UserDefaults.standard.string(forKey: "home.startPage") != "Chat"
    }
}

struct TideHome: View {
    private var scene: TideScene { profiles.scene }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.channelAccent) private var accent
    @Environment(ChatProfiles.self) private var profiles
    @Environment(ChatList.self) private var chats
    @Environment(ChatOutbox.self) private var outbox
    @Environment(ConnectionState.self) private var connection
    @Environment(AppStore.self) private var store
    @AppStorage(SceneWeather.key) private var weather = SceneWeather.clear
    @AppStorage("home.animateScene") private var animateScene = true
    @State private var expanded = false
    @State private var choosingScene = false
    @State private var activity: TaskThreadTarget?
    let item: TaskItem?
    let taskReadFailed: Bool
    let menu: () -> Void
    let profile: () -> Void
    let openChat: (Bool) -> Void
    let tasks: (String?) -> Void
    let settings: () -> Void

    private var paper: Color { Theme.background }

    private var connectedAccount: Bool {
        #if DEBUG
        if TaskSamples.any { return true }
        #endif
        return store.activeMac != nil
    }

    private var chatPreview: String? {
        guard let id = chats.state.shown.convID, chats.state.shown.mac == store.activeMac?.id,
              let text = chats.convs.first(where: { $0.id == id })?.last?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }
        return text
    }

    private var headline: String {
        if let item { return item.title }
        if !connectedAccount { return "Connect your Mac" }
        if chats.error != nil { return "Your Mac did not answer" }
        return chatPreview == nil ? "What is on your mind?" : "Pick up where you left off"
    }

    private var summary: String {
        if let item {
            switch item.look.state {
            case .needsInput: return "Kessik needs your answer before work can continue."
            case .working: return "Work is in progress. You can keep chatting while this task runs."
            case .ready: return "The result is ready for you to review."
            case .failed: return "This task stopped. Open the activity to see what happened."
            case .yourTurn: return "Kessik finished its turn. You can review the activity or reply."
            default: return item.detail ?? ""
            }
        }
        if !connectedAccount { return "Choose a Mac in Settings to start a conversation and see your tasks." }
        if chats.error != nil { return "Check the connection in Settings. Your chat and tasks stay on your Mac." }
        if taskReadFailed { return "Open Tasks to try loading your latest work again." }
        return chatPreview ?? "Start a conversation or choose a project from the menu."
    }

    var body: some View {
        @Bindable var profiles = profiles
        GeometryReader { proxy in
            let compact = scene == .plain || proxy.size.height < 460 || typeSize.isAccessibilitySize
            let hero = compact ? CGFloat(0) : min(312, max(190, proxy.size.height * 0.36))
            let top = proxy.safeAreaInsets.top
            VStack(spacing: 0) {
                header(plain: compact)
                    .opacity(expanded ? 0 : 1)
                if !compact {
                    greeting
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.52), radius: 7)
                        .padding(.top, 14)
                        .frame(maxWidth: .infinity)
                        .frame(height: hero-54, alignment: .top)
                        .overlay {
                            Button(action: toggleLandscape) {
                                Color.clear.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show landscape full screen")
                            .accessibilityValue(scene.rawValue)
                        }
                        .opacity(expanded ? 0 : 1)
                }
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if compact { greeting.padding(.bottom, 6) }
                            focus
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 22)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    dock
                }
                .background(paper, in: UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32))
                .offset(y: expanded && !reduceMotion ? proxy.size.height + proxy.safeAreaInsets.bottom - hero : 0)
                .opacity(expanded && reduceMotion ? 0 : 1)
            }
            .allowsHitTesting(!expanded)
            .accessibilityHidden(expanded)
            .background {
                if !compact || expanded {
                    landscape(headerHeight: top + hero + 32, inset: top)
                        .ignoresSafeArea()
                }
            }
            .overlay {
                if expanded {
                    Button(action: toggleLandscape) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close full-screen landscape")
                    .accessibilityValue(scene.rawValue)
                    .accessibilityAction(.escape, toggleLandscape)
                    .ignoresSafeArea()
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: scene)
        }
        .background(paper.ignoresSafeArea())
        .sheet(isPresented: $choosingScene) {
            SceneChooser(scene: $profiles.scene, weather: $weather, animate: $animateScene)
        }
        .fullScreenCover(item: $activity) { target in TaskThreadView(target: target) }
        .statusBarHidden(expanded)
        .persistentSystemOverlays(expanded ? .hidden : .automatic)
    }

    private func toggleLandscape() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .timingCurve(0.32, 0, 0.16, 1, duration: 0.62)) {
            expanded.toggle()
        }
    }

    private func landscape(headerHeight: CGFloat, inset: CGFloat) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = max(size.width / 400, size.height / 345)
            let width = expanded ? 400 * scale : size.width
            let height = expanded ? 345 * scale : headerHeight
            // Keep the live scene running through the zoom. Reduce Motion crossfades the two crops.
            artwork(animate: !choosingScene && activity == nil)
                .frame(width: width, height: height)
                .offset(x: (size.width - width) * sceneAnchor,
                        y: expanded ? (size.height - height) * 0.7 : 0)
                .id(reduceMotion && expanded)
                .transition(.opacity)
                .overlay(alignment: .topLeading) {
                    if scheme == .light {
                        LinearGradient(stops: [.init(color: .white.opacity(0.74), location: 0),
                                               .init(color: .white.opacity(0.56), location: 0.42),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(width: size.width, height: inset + 26)
                            .opacity(expanded ? 0 : 1)
                    }
                }
        }
        .clipped()
    }

    private func artwork(animate: Bool) -> some View {
        TideArtwork(scene: scene, animate: animateScene && animate, weather: weather)
    }

    // Position the portrait crop around the main features of each 400 by 345 scene.
    private var sceneAnchor: CGFloat {
        switch scene {
        case .harbor: 0.75
        case .lights, .coast: 0.9
        case .grove: 0.2
        case .skyline: 0.12
        case .hills: 0.35
        case .mesa, .plain: 0.5
        }
    }

    private var greeting: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tick in
            let hour = Calendar.current.component(.hour, from: tick.date)
            Text(hour < 5 || hour >= 17 ? "Good evening." : hour < 12 ? "Good morning." : "Good afternoon.")
                .font(.system(.largeTitle, design: .serif))
                .tracking(-0.8)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func header(plain: Bool) -> some View {
        let current = profiles.profile()
        let busy = chats.state.shown.convID.map { chats.writing.contains($0) } ?? false
        let mood = AgentMood.resolve(AgentSignals(link: .init(connection.status), working: busy))
        return HStack {
            headerButton("line.3.horizontal", "Open the menu", plain, menu)
            Spacer()
            Button(action: profile) {
                HStack(spacing: 7) {
                    AgentMark(style: current.style, state: mood, size: 28,
                              colorOverride: plain ? current.accent : .white)
                    Text("Kessik").font(.headline)
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Kessik, profile and capabilities")
            Spacer()
            headerButton("photo.on.rectangle", "Choose scene", plain) { choosingScene = true }
                .accessibilityValue(scene.rawValue)
        }
        .foregroundStyle(plain ? Color.primary : .white)
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .frame(height: 54)
    }

    private func headerButton(_ symbol: String, _ label: String, _ plain: Bool,
                              _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .background(plain ? Color.secondary.opacity(0.1) : .white.opacity(0.14), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(plain ? 0 : 0.15)))
        }
        .accessibilityLabel(Text(label))
    }

    @ViewBuilder private var focus: some View {
        if let repo = item?.repo {
            Button { tasks(repo) } label: {
                HStack(spacing: 7) {
                    Image(systemName: "folder")
                    Text(verbatim: repo).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
            .tint(profiles.profile(repo).accent)
            .accessibilityHint("Show tasks for this project")
        }
        Text(verbatim: headline)
            .font(.system(.title, design: .serif))
            .tracking(-0.55)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        Text(verbatim: summary)
            .font(.body)
            .foregroundStyle(Theme.textSecondary)
            .lineSpacing(3)
            .lineLimit(4)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 22) { actions }
            VStack(alignment: .leading, spacing: 6) { actions }
        }
        .padding(.top, 10)
    }

    private var needsSettings: Bool { item == nil && (!connectedAccount || chats.error != nil) }

    @ViewBuilder private var actions: some View {
        Button {
            if let item {
                activity = TaskThreadTarget.open(item, mac: store.activeMac?.id)
            } else if needsSettings {
                settings()
            } else { openChat(false) }
        } label: {
            HStack(spacing: 9) {
                Text(item != nil ? "Open task" : needsSettings ? "Settings" : "Open chat")
                Image(systemName: "arrow.right")
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .foregroundStyle(paper)
            .background(Color.primary, in: Capsule())
        }
        .buttonStyle(.plain)
        Button { tasks(nil) } label: {
            Label("All tasks", systemImage: "checklist")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
        }
        .tint(accent)
    }

    private var dock: some View {
        HStack(spacing: 6) {
            Menu {
                Button("Open chat", systemImage: "bubble.left") { openChat(false) }
                Button("All tasks", systemImage: "checklist") { tasks(nil) }
                Button("Change scene", systemImage: "photo") { choosingScene = true }
                Button("Settings", systemImage: "gearshape") { settings() }
            } label: {
                Image(systemName: "plus")
                    .frame(width: 44, height: 44)
                    .background(.secondary.opacity(0.1), in: Circle())
            }
            .accessibilityLabel("Quick actions")
            Button { openChat(true) } label: {
                Text(outbox.draft.isEmpty ? "Message Kessik" : outbox.draft)
                    .foregroundStyle(outbox.draft.isEmpty ? Color.secondary : .primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .padding(.leading, 4)
            }
            .accessibilityLabel("Message Kessik")
            Button { openChat(false) } label: {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .background(accent.opacity(0.12), in: Circle())
            }
            .accessibilityLabel("Continue chat")
        }
        .buttonStyle(.plain)
        .padding(6)
        .background(scheme == .dark ? .white.opacity(0.065) : Color.white, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.09)))
        .shadow(color: .black.opacity(0.05), radius: 12, y: 4)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

private struct SceneChooser: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.channelAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var scene: TideScene
    @Binding var weather: SceneWeather
    @Binding var animate: Bool
    @AppStorage("home.startPage") private var startPage = "Home"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Weather").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                             count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 8) {
                        ForEach(SceneWeather.allCases, id: \.self) { choice in
                            Button {
                                weather = choice
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: choice.symbol).font(.body)
                                    Text(choice.rawValue).font(.footnote.weight(.medium))
                                }
                                .frame(maxWidth: .infinity, minHeight: 62)
                                .background(weather == choice ? accent.opacity(0.18) : Color.secondary.opacity(0.08),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .overlay(RoundedRectangle(cornerRadius: 15)
                                    .strokeBorder(weather == choice ? accent : Color.clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.rawValue)
                            .accessibilityAddTraits(weather == choice ? .isSelected : [])
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 12)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16),
                                         count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 20) {
                    ForEach([TideScene.harbor, .plain] + TideScene.allCases.filter { $0 != .plain && $0 != .harbor }, id: \.self) { choice in
                        Button {
                            scene = choice
                            dismiss()
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Color.secondary.opacity(0.08)
                                if choice == .plain {
                                    Image(systemName: "circle.slash").font(.title2).foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                } else {
                                    TideArtwork(scene: choice, weather: weather)
                                }
                                if choice == scene {
                                    Image(systemName: "checkmark.circle.fill").font(.title3)
                                        .symbolRenderingMode(.palette).foregroundStyle(.white, accent)
                                        .shadow(radius: 3).padding(9)
                                }
                            }
                            .aspectRatio(1.55, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                                scene == choice ? accent : Color.clear, lineWidth: 3))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.rawValue)
                        .accessibilityAddTraits(choice == scene ? .isSelected : [])
                    }
                }
                .padding(20)
                VStack(spacing: 14) {
                    Toggle("Animate landscapes", isOn: $animate)
                    HStack {
                        Text("Open to")
                        Spacer()
                        Picker("Open to", selection: $startPage) {
                            Text("Home").tag("Home")
                            Text("Chat").tag("Chat")
                        }
                        .pickerStyle(.segmented).frame(maxWidth: 195)
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 18)
            }
            .navigationTitle("Home appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }
}
