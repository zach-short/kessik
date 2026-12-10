import SwiftUI

/// What the big pad in the Remote tab does.
enum RemotePad: String, CaseIterable, Identifiable {
    case pointer, arrows

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pointer: "Pointer"
        case .arrows: "D-pad"
        }
    }
}

/// The Remote tab: a remote control for a Mac that is connected to a TV or monitor. A pad moves
/// the pointer or sends arrow keys, and the buttons below it send Back, Home, Search, volume and
/// playback keys.
struct RemoteView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(RemoteLink.self) private var remote
    @Environment(\.showTab) private var showTab
    @AppStorage(SettingsKey.remotePad) private var pad = RemotePad.pointer
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @State private var typing = false
    @State private var taps = 0
    /// True after the first touch on the pad. The pad hint hides from then on.
    @State private var touched = false
    /// True while the Remote setup flow is open.
    @State private var settingUp = false

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            PageHeader(title: "Remote", state: pageState) {
                if remote.isConnected { toolbarButtons }
            }
            if remote.isConnected {
                // The Mac ignores the remote until Accessibility is on: one plain way to the flow.
                if case .connected(trusted: false) = remote.state {
                    CalmActionButton(CalmAction("Set up", role: .plain) { settingUp = true })
                }
                controls.padding(.horizontal, Theme.Space.l)
            } else {
                // The header holds the one sentence, so the body holds only the action or a spinner.
                Spacer(minLength: 0)
                if pageState.kind == .loading {
                    ProgressView().tint(Theme.textSecondary)
                } else if let action = pageState.action {
                    CalmActionButton(action).padding(.horizontal, Theme.Space.l)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.bottom, Theme.Space.m)
        .background(Theme.background)
        .background {
            KeyCatcher(active: $typing) { remote.send($0) }
                .frame(width: 1, height: 1)
                .opacity(0)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in hapticsEnabled }
        // The Sessions login carries the remote. Connect when it is up, and again after it comes back.
        .task(id: link.state == .connected) {
            if link.state == .connected {
                await remote.connect(through: link)
            } else {
                remote.disconnect()
                link.connectSavedOnce()
            }
        }
        .onChange(of: remote.isConnected) { _, connected in
            if !connected { typing = false }
        }
        .onDisappear {
            typing = false
            remote.disconnect()
        }
        .fullScreenCover(isPresented: $settingUp) {
            RemoteSetupFlow { settingUp = false }
        }
        // The flow's check connects the remote. After it, connect once more if it did not.
        .onChange(of: settingUp) { _, open in
            if !open, link.state == .connected, !remote.isConnected {
                Task { await remote.connect(through: link) }
            }
        }
    }

    // MARK: Parts

    /// The pad and the buttons. They are off until the Mac has accepted the phone.
    private var controls: some View {
        VStack(spacing: Theme.Space.m) {
            padSurface
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 120)
            Picker("Pad", selection: $pad) {
                ForEach(RemotePad.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: Theme.Space.m) {
                RemoteButtonView(symbol: "arrow.left", label: "Back") { press(.action(.back)) }
                RemoteButtonView(symbol: "house", label: "Home") { press(.action(.home)) }
                RemoteButtonView(symbol: "magnifyingglass", label: "Search") {
                    press(.action(.search))
                    // Spotlight is open on the Mac, so the next thing is to type.
                    typing = true
                }
            }
            // The keyboard takes half the screen. The pad and the first row matter more than these.
            if !typing {
                HStack(spacing: Theme.Space.m) {
                    RemoteButtonView(symbol: "speaker.minus", label: "Volume down", repeats: true) { press(.action(.volumeDown)) }
                    RemoteButtonView(symbol: "speaker.slash", label: "Mute") { press(.action(.mute)) }
                    RemoteButtonView(symbol: "speaker.plus", label: "Volume up", repeats: true) { press(.action(.volumeUp)) }
                }
                HStack(spacing: Theme.Space.m) {
                    RemoteButtonView(symbol: "backward.fill", label: "Previous") { press(.action(.previous)) }
                    RemoteButtonView(symbol: "playpause.fill", label: "Play or pause") { press(.action(.playPause)) }
                    RemoteButtonView(symbol: "forward.fill", label: "Next") { press(.action(.next)) }
                }
            }
        }
    }

    /// Power and keyboard, next to the title. They show only while the remote is connected.
    private var toolbarButtons: some View {
        HStack(spacing: Theme.Space.s) {
            Button {
                press(.action(.power))
            } label: {
                Image(systemName: "power")
                    .font(.appBody.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(Theme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.stroke))
            }
            .accessibilityLabel("Sleep or wake the display")

            Button {
                typing.toggle()
            } label: {
                Image(systemName: typing ? "keyboard.chevron.compact.down" : "keyboard")
                    .font(.appBody.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(Theme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.stroke))
            }
            .accessibilityLabel(typing ? "Hide the keyboard" : "Type on the Mac")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.textPrimary)
    }

    /// The one state of the page and its one sentence. No raw error, hostname or address.
    private var pageState: PageState {
        if store.activeMac == nil {
            return .empty("No Mac yet. Add one to use the remote.",
                          CalmAction("Open Settings") { showTab(.settings) })
        }
        if remote.isConnected {
            if case .connected(trusted: false) = remote.state {
                return .ready("The Mac ignores the remote until you allow Kessik Remote in System Settings, Privacy & Security, Accessibility.")
            }
            return .ready("Connected. Use the pad and the buttons.")
        }
        if link.state == .connecting || remote.state == .connecting {
            return .loading("Connecting to Mac...")
        }
        if case .failed(let message) = remote.state, link.state == .connected {
            // Kessik Remote was never opened on this Mac: the tab is not set up yet.
            if message == RemoteLink.notInstalled {
                return .empty("Remote is not set up on this Mac yet.",
                              CalmAction("Set up") { settingUp = true })
            }
            return .error("The remote did not connect. Check that Kessik Remote runs on the Mac.",
                          CalmAction("Try again") { Task { await remote.connect(through: link) } })
        }
        return .offline("Not connected. Log in on Sessions to use the remote.",
                        CalmAction("Open Sessions") { showTab(.sessions) })
    }

    @ViewBuilder
    private var padSurface: some View {
        switch pad {
        case .pointer:
            Trackpad(send: { remote.send($0) }, tapped: { taps += 1 }, touchStarted: { touched = true })
                .overlay(alignment: .bottom) {
                    if !touched {
                        Text("Drag to move. Tap to click. Two fingers scroll. Touch and hold to drag.")
                            .font(.appCaption2)
                            .foregroundStyle(Theme.textTertiary)
                            .multilineTextAlignment(.center)
                            .padding(Theme.Space.m)
                            .allowsHitTesting(false)
                    }
                }
                .card()
                .accessibilityLabel("Trackpad")
        case .arrows:
            DPad { press(.key($0)) }
        }
    }

    private func press(_ command: RemoteCommand) {
        taps += 1
        remote.send(command)
    }
}

/// A round pad with four arrow keys and OK in the middle. A held arrow repeats.
private struct DPad: View {
    var press: (RemoteKey) -> Void

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                Circle()
                    .fill(Theme.surface)
                    .overlay(Circle().strokeBorder(Theme.stroke))
                arrow(.up, "chevron.up", side: side).offset(y: -side * 0.33)
                arrow(.down, "chevron.down", side: side).offset(y: side * 0.33)
                arrow(.left, "chevron.left", side: side).offset(x: -side * 0.33)
                arrow(.right, "chevron.right", side: side).offset(x: side * 0.33)
                Button {
                    press(.enter)
                } label: {
                    Text("OK")
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: side * 0.34, height: side * 0.34)
                        .background(Theme.surfaceRaised, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.stroke))
                        .contentShape(Circle())
                }
                .buttonStyle(.press(scale: 0.94))
                .accessibilityLabel("OK")
            }
            .frame(width: side, height: side)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }

    private func arrow(_ key: RemoteKey, _ symbol: String, side: CGFloat) -> some View {
        Button {
            press(key)
        } label: {
            Image(systemName: symbol)
                .font(.appTitle2.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: side * 0.3, height: side * 0.3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press(scale: 0.94))
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(key.rawValue.capitalized)
    }
}

private struct RemoteButtonView: View {
    var symbol: String
    var label: String
    var repeats = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.appTitle3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .card()
                .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.press(scale: 0.94))
        .buttonRepeatBehavior(repeats ? .enabled : .disabled)
        .accessibilityLabel(label)
    }
}

/// Settings > Tabs > Remote: turns the tab on, and opens the setup flow.
struct RemoteSection: View {
    @Environment(RemoteLink.self) private var remote
    @AppStorage(SettingsKey.remoteEnabled) private var enabled = false
    @State private var settingUp = false

    var body: some View {
        Section {
            Toggle("Remote tab", isOn: $enabled)
        } header: {
            Text("Remote")
        } footer: {
            Text("A remote control for a Mac that is connected to a TV or monitor: a trackpad, arrow keys, volume and playback. It needs Kessik Remote on the Mac.")
        }
        Section {
            SetupRow(title: "Set up Remote") { settingUp = true }
        } footer: {
            Text("Install Kessik Remote, allow it on the Mac, and check that it answers.")
        }
        .fullScreenCover(isPresented: $settingUp) {
            RemoteSetupFlow {
                // The check leaves the remote connected. The Remote tab connects it again when it shows.
                remote.disconnect()
                settingUp = false
            }
        }
    }
}

#Preview {
    RemoteView()
        .environment(AppStore.preview)
        .environment(MacLink(host: AppStore.preview.hosts[0]))
        .environment(RemoteLink())
        .preferredColorScheme(.dark)
}
