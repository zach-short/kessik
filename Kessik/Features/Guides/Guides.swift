import SwiftUI

/// A how-to page: numbered steps, then fixes for the errors the app shows. Text is Markdown, so
/// `code` and *emphasis* render.
struct Guide: Identifiable, Hashable {
    let id: String
    var title: String
    var symbol: String
    var summary: String
    var steps: [Step]
    var fixesTitle = "If it does not work"
    var fixes: [Fix] = []
    /// The step flow that walks through this guide, if it has one. The guide then opens with a
    /// button that starts it.
    var flow: Flow? = nil

    /// The setup guides that are also step flows (design 6.3 and 7).
    enum Flow: Hashable {
        /// The first-run flow: find the Mac, log in with a key, open Sessions.
        case firstRun
        /// The connect guide: Is the Mac on, Remote Login, Find the Mac, user name.
        case connect
    }

    struct Step: Hashable {
        var title: String
        var text: String
        /// Shown in a box with a copy button, for the user to run on the Mac.
        var command: String?
        /// Adds a button that goes to this tab.
        var opens: AppTab?
        /// Shown in place of the step number, for a guide that is not a sequence.
        var symbol: String?
    }

    struct Fix: Hashable {
        var problem: String
        var fix: String
    }
}

extension Guide {
    static let all: [Guide] = [.setUp, .connectMac, .sshKey, .claudeSetup, .terminal]

    /// The first-run flow as a guide, so it can run again from About > Guides.
    static let setUp = Guide(
        id: "set-up",
        title: "Set up Kessik",
        symbol: "checklist",
        summary: "The steps of the first run. Go through them again to add a Mac and log in to it with a key.",
        steps: [
            Step(title: "Find your Mac",
                 text: "Pick the Mac from the list of Macs on this Wi-Fi, or enter its address. A Mac shows in the list when Remote Login is on."),
            Step(title: "Log in with a key",
                 text: "Enter the Mac user name and password once. Kessik makes a key on this phone, adds it to the Mac, then checks that the Mac takes it."),
            Step(title: "Open Sessions",
                 text: "Start a Claude Code session or open the terminal on the Mac.",
                 opens: .sessions),
        ],
        flow: .firstRun
    )

    static let connectMac = Guide(
        id: "connect-mac",
        title: "Connect to a Mac",
        symbol: "laptopcomputer",
        summary: "Set up the Mac once. Then this phone can open Claude Code on it from any network.",
        steps: [
            Step(title: "Turn on Remote Login",
                 text: "On the Mac, open System Settings > General > Sharing. Turn on Remote Login. The Mac then accepts SSH logins."),
            Step(title: "Put both on Tailscale",
                 text: "Install Tailscale on the Mac and on this phone. Sign in to the same account on both. The phone can then reach the Mac away from home."),
            Step(title: "Find the hostname",
                 text: "On the Mac's Wi-Fi, tap Find Macs on this Wi-Fi in Settings (in Add Mac when a Mac is already saved) and pick the Mac. Or open Tailscale on this phone and use the Mac's name, such as `my-mac.tailnet-name.ts.net`, or its 100.x address.",
                 opens: .settings),
            Step(title: "Find the username",
                 text: "On the Mac, open Terminal and run this command. It prints the short username.",
                 command: "whoami"),
            Step(title: "Save the Mac in Settings",
                 text: "Enter the hostname and the username. Leave the port empty to use 22. A pasted line such as `ssh -p 2222 me@my-mac` fills the hostname, username and port. Tap Save.",
                 opens: .settings),
            Step(title: "Connect",
                 text: "In the Sessions tab, type the Mac's login password and tap Connect. The first connection saves the Mac's host key. If that key changes later, the app stops the connection.",
                 opens: .sessions),
            Step(title: "Use it away from home",
                 text: "A Mac found on Wi-Fi has a `.local` name, which works only on that Wi-Fi. After you connect, the Sessions tab offers the Mac's Tailscale address. Tap it to connect from any network."),
        ],
        fixesTitle: "If it does not connect",
        fixes: [
            Fix(problem: "\"Refused the connection\"",
                fix: "Remote Login is off. Turn it on in System Settings > General > Sharing on the Mac."),
            Fix(problem: "\"Was not found\" or \"did not answer\"",
                fix: "Check that Tailscale is on for this phone and for the Mac. Check that the Mac is awake. A `.local` name works only on the Mac's Wi-Fi."),
            Fix(problem: "No Macs found on this Wi-Fi",
                fix: "Turn on Remote Login on the Mac, and join the same Wi-Fi. Check that Local Network is on for Kessik in iOS Settings > Privacy & Security > Local Network."),
            Fix(problem: "\"The Mac refused the login\"",
                fix: "Check the username, and use the password you type to log in to the Mac."),
            Fix(problem: "An error that starts with \"Jump host:\"",
                fix: "The app did not get past the jump host. Check its hostname, port and username under Jump host in the Mac's settings. Save its password there, or add this phone's key to `~/.ssh/authorized_keys` on the jump host."),
            Fix(problem: "An error that starts with \"Mac, through\"",
                fix: "The jump host worked, and the Mac failed. Use the Mac's name or address as the jump host sees it. The jump host must allow TCP forwarding (`AllowTcpForwarding yes`)."),
        ],
        flow: .connect
    )

    static let sshKey = Guide(
        id: "ssh-key",
        title: "Log in without a password",
        symbol: "key",
        summary: "Add this phone's SSH key to the Mac. Then Connect works with an empty password.",
        steps: [
            Step(title: "Make a key",
                 text: "In Settings > Security > SSH key, pick a Key type and tap Generate SSH key. To use an ed25519 or ECDSA key you already have, pick the first Key type (Ed25519) and tap *Import key*, then paste or choose its private key file. When a key exists, *Import key* is in the *Manage key* menu. That key stays in this phone's Keychain. A Secure Enclave key never leaves this iPhone and asks for Face ID at each login. The Mac accepts both kinds with no change to its settings.",
                 opens: .settings),
            Step(title: "Connect with the password",
                 text: "Connect once in the Sessions tab with the Mac's password.",
                 opens: .sessions),
            Step(title: "Add the key to the Mac",
                 text: "In Settings > Security > SSH key, tap *Add to* and the Mac's hostname. The app adds the public key to `~/.ssh/authorized_keys` on the Mac.",
                 opens: .settings),
            Step(title: "Connect with no password",
                 text: "Leave the password empty and tap Connect. The app tries the key first, then a saved password."),
        ],
        fixes: [
            Fix(problem: "The Mac accepts keys only",
                fix: "In Settings > Security > SSH key, open *Manage key* and tap *Copy public key* or *Share public key*. On the Mac, add it as a new line in `~/.ssh/authorized_keys`."),
            Fix(problem: "The key stopped working",
                fix: "*New key* in the *Manage key* menu replaces the old key. Add the new key to the Mac again."),
            Fix(problem: "Import says the key type is not supported",
                fix: "The app imports ed25519 and ECDSA keys in OpenSSH format only. It does not import RSA keys. Make one on the Mac with `ssh-keygen -t ed25519`, or tap Generate SSH key."),
            Fix(problem: "Import says the encryption cannot be read",
                fix: "The app reads keys with a passphrase when they use aes256-ctr, the ssh-keygen default. For other keys, run `ssh-keygen -p -f <file>` on a copy of the key on the Mac, set an empty passphrase, and import the copy."),
            Fix(problem: "The Secure Enclave key stopped working after a Face ID change",
                fix: "A reset of Face ID, or a new appearance, locks the old Secure Enclave key for good. Connect with the password, then tap *New key* in the *Manage key* menu, and *Add to* again."),
            Fix(problem: "Face ID was canceled at login",
                fix: "The app then skips the key and tries the saved password. Tap Connect again to use the key."),
        ]
    )

    static let claudeSetup = Guide(
        id: "claude-setup",
        title: "Set up Claude Code on the Mac",
        symbol: "sparkles",
        summary: "The app opens Claude Code in tmux on the Mac. A tmux session keeps running when this phone disconnects.",
        steps: [
            Step(title: "Install tmux",
                 text: "On the Mac, install tmux with Homebrew.",
                 command: "brew install tmux"),
            Step(title: "Install Claude Code",
                 text: "Run the installer. Then run `claude` once in Terminal to sign in.",
                 command: "curl -fsSL https://claude.ai/install.sh | bash"),
            Step(title: "Put repos in ~/Developer or ~/Projects",
                 text: "The folder list shows the folders in `~/Developer/<owner>/` and `~/Projects` on the Mac, newest first, such as `~/Developer/me/app`. For another folder, type its path, such as `~/code/app`."),
            Step(title: "Start a session",
                 text: "In the Sessions tab, tap New Claude session and pick a folder. The session starts on the Mac in the background, in a tmux session with the folder's name, with Remote Control on. The first time Claude Code opens a folder it asks whether you trust it, and the terminal opens so you can answer. To run another command in its place, such as `codex`, set Start command in the Mac's settings. The terminal then opens at once.",
                 opens: .sessions),
            Step(title: "Open Claude or the terminal",
                 text: "When the session is running, tap Open Claude, or open the Claude app yourself, tap Code and pick the session. No app? Open claude.ai/code in a browser. Tap Open terminal to work in this app instead."),
            Step(title: "Come back to it",
                 text: "Close the terminal at any time. Claude keeps running on the Mac. Tap the session in the Sessions tab to attach again. Touch and hold it to kill it."),
        ],
        fixes: [
            Fix(problem: "\"tmux is not installed\"",
                fix: "The app looks for tmux in `/opt/homebrew/bin` and `/usr/local/bin`. Install it with Homebrew, then pull down on the Sessions tab to refresh."),
            Fix(problem: "\"claude: command not found\"",
                fix: "The installer puts `claude` in `~/.local/bin`. Add that folder to PATH in `~/.zshrc` on the Mac."),
            Fix(problem: "\"Claude Code ended as soon as it started\"",
                fix: "The Mac could not run `claude`. Run `claude` once in Terminal on the Mac to check it works and is signed in. The installer puts it in `~/.local/bin`, so add that folder to PATH in `~/.zshrc`."),
            Fix(problem: "The session is not in the Claude app",
                fix: "Remote Control needs a claude.ai login on the Mac (Pro, Max, Team or Enterprise), not an API key. Claude Code may also be waiting for an answer. Tap the session in the Sessions tab to open the terminal and look for the question or the error. Run `/login` in Claude Code to sign in with claude.ai."),
            Fix(problem: "\"No folders in ~/Developer or ~/Projects\"",
                fix: "Make the folder on the Mac, or type a full path in the folder list."),
        ]
    )

    static let terminal = Guide(
        id: "terminal",
        title: "Use the terminal",
        symbol: "keyboard",
        summary: "Keys, replies and commands for a terminal on a small screen.",
        steps: [
            Step(title: "Key bar",
                 text: "The bar above the keyboard has esc, ctrl, tab, arrows and symbols. Tap ctrl, then a letter, to send a control key. For example, ctrl then c stops a command. Settings > Terminal > Haptics on key taps sets the haptics for the bar and the reply chips. Letter keys follow iOS Settings > Sounds & Haptics > Keyboard Feedback.",
                 symbol: "control"),
            Step(title: "Copy and paste",
                 text: "Select text, then tap Copy at the right of the key bar. With no selection, Copy takes the whole screen. Paste types the clipboard.",
                 symbol: "doc.on.doc"),
            Step(title: "Reply chips",
                 text: "The chips above the terminal type a saved reply and Return, such as `continue`. Edit them in Settings > Terminal > Snippets.",
                 opens: .settings, symbol: "text.bubble"),
            Step(title: "Command snippets",
                 text: "Saved commands show in the Sessions tab. Tap one to run it in a new terminal on the Mac. The app asks first.",
                 symbol: "bolt"),
            Step(title: "Reconnect",
                 text: "If the network drops, the last screen stays. Tap Reconnect to attach to the same tmux session again.",
                 symbol: "arrow.clockwise"),
            Step(title: "Search the history",
                 text: "In the tools menu at the top right, Search the scrollback reads the last 10,000 lines of the tmux session. Type text to show only the lines that hold it. Tap a line to copy it.",
                 symbol: "magnifyingglass"),
            Step(title: "Send a file",
                 text: "In the tools menu, Send a file copies a file from Files to `/tmp/kessik` on the Mac and types its path. The limit is 100 MB.",
                 symbol: "doc"),
        ],
        fixes: [
            Fix(problem: "\"tmux could not read this session\"",
                fix: "The tmux session closed or was renamed on the Mac. Close the terminal and open the session again from the Sessions tab."),
        ]
    )
}

/// One guide. `from` is the tab that shows it, so a step does not offer a button to that same tab.
struct GuideView: View {
    var guide: Guide
    var from: AppTab
    @Environment(\.dismiss) private var dismiss
    @Environment(\.showTab) private var showTab
    @State private var running: Flow?

    typealias Flow = Guide.Flow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(guide.summary)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, Theme.Space.xs)

                if let flow = guide.flow {
                    CalmActionButton(CalmAction("Go step by step") { running = flow })
                        .padding(.bottom, Theme.Space.s)
                }

                ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                    StepCard(number: index + 1, step: step, opens: step.opens == from ? nil : step.opens) { tab in
                        dismiss()
                        showTab(tab)
                    }
                }

                if !guide.fixes.isEmpty {
                    SectionLabel(guide.fixesTitle)
                        .padding(.top, Theme.Space.m)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(guide.fixes.enumerated()), id: \.offset) { index, fix in
                            if index > 0 { Divider().overlay(Theme.stroke) }
                            FixRow(fix: fix)
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.s)
            .padding(.bottom, Theme.Space.xl)
        }
        .background(Theme.background)
        .navigationTitle(guide.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $running) { flow in
            switch flow {
            case .firstRun:
                OnboardingFlow(onFinish: { running = nil }, onOpenSessions: {
                    running = nil
                    dismiss()
                    showTab(.sessions)
                })
            case .connect: ConnectFlow { running = nil }
            }
        }
    }
}

extension Guide.Flow: Identifiable {
    var id: Self { self }
}

/// A guide in a sheet, for tabs that have no navigation stack to push it on.
struct GuideSheet: View {
    var guide: Guide
    var from: AppTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            GuideView(guide: guide, from: from)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .presentationBackground(Theme.background)
    }
}

private struct StepCard: View {
    var number: Int
    var step: Guide.Step
    var opens: AppTab?
    var onOpen: (AppTab) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            marker
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text(step.title)
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                Text(LocalizedStringKey(step.text))
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let command = step.command {
                    CommandBox(command: command)
                }
                if let opens {
                    Button { onOpen(opens) } label: {
                        Label("Open \(opens.title)", systemImage: "arrow.up.forward")
                            .font(.appSubheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    .padding(.top, Theme.Space.xs)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.l)
        .card()
    }

    private var marker: some View {
        Group {
            if let symbol = step.symbol {
                Image(systemName: symbol)
                    .font(.appCaption.weight(.semibold))
            } else {
                Text("\(number)")
                    .font(.appFootnote.weight(.bold))
            }
        }
        .foregroundStyle(Theme.accent)
        .frame(width: 26, height: 26)
        .background(Theme.accent.opacity(0.12), in: Circle())
        .accessibilityHidden(true)
    }
}

/// A command to run on the Mac. Copy puts it on the clipboard, which Universal Clipboard can
/// carry to the Mac.
private struct CommandBox: View {
    var command: String
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            Text(command)
                .font(Theme.mono)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                UIPasteboard.general.string = command
                copied = true
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(copied ? Theme.online : Theme.textSecondary)
                    .frame(width: 20, height: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copied ? "Copied" : "Copy command")
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

private struct FixRow: View {
    var fix: Guide.Fix

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(fix.problem)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(LocalizedStringKey(fix.fix))
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
    }
}

#Preview {
    GuideSheet(guide: .connectMac, from: .sessions)
        .preferredColorScheme(.dark)
}
