import SwiftUI

/// Settings > Security: the SSH key and the saved passwords each open their own screen, and the
/// app lock switch stays here (item 132). Turning the lock on or off asks for Face ID first, so the
/// check works before the app depends on it, and so someone else holding the phone cannot turn it off.
struct SecuritySection: View {
    @State private var lockOn = AppLock.isEnabled()
    @State private var pageOn = AppLock.aboutMeEnabled()
    @State private var checking = false
    @State private var status: String?
    @State private var keySummary = SecuritySection.currentKeySummary()
    @State private var passwordCount = SavedPassword.count

    var authenticator: Authenticator = DeviceOwnerAuthenticator()
    var lock: AppLock = .shared

    var body: some View {
        CalmCard {
            NavigationLink {
                SSHKeyView()
            } label: {
                CalmLinkLabel("SSH key", value: keySummary)
            }
            .buttonStyle(.plain)
            .onAppear { keySummary = Self.currentKeySummary() }
            NavigationLink {
                PasswordsView()
            } label: {
                CalmLinkLabel("Passwords", value: "\(passwordCount)")
            }
            .buttonStyle(.plain)
            .onAppear { passwordCount = SavedPassword.count }
            CalmRow {
                Toggle("Lock Kessik with Face ID", isOn: Binding(get: { lockOn }, set: { change($0) }))
                    .disabled(checking)
            }
            if Edition.current.hasAssistant {
                CalmRow {
                    Toggle("Lock About me with Face ID", isOn: Binding(get: { pageOn }, set: { change($0, page: true) }))
                        .disabled(checking)
                }
            }
        }
        // A Face ID problem shows here, in place of the note.
        CalmFootnote(status ?? Self.note(lockOn: lockOn, home: Edition.current.hasAssistant, pageOn: pageOn))
    }

    /// The note under the switch. About me and approvals are in Kessik Home only.
    static func note(lockOn: Bool, home: Bool, pageOn: Bool = false) -> String {
        let app = lockOn ? "Kessik locks at launch and after five minutes away."
            : "Kessik opens without a check. Keys and approvals can still require Face ID."
        guard home else { return lockOn ? app : "Secure Enclave keys can still require Face ID." }
        return app + (pageOn ? " About me asks every time you open it." : " About me opens without a separate check.")
    }

    /// The type of the key in use, or "None" when there is no key yet.
    private static func currentKeySummary() -> String {
        let kind = LoginKeyKind.current
        guard PhoneKey.publicLine(kind) != nil else { return "None" }
        return kind == .ed25519 ? DeviceKey.label : kind.label
    }

    private func change(_ on: Bool, page: Bool = false) {
        guard !checking else { return }
        checking = true
        status = nil
        Task {
            defer { checking = false }
            do {
                if page {
                    try await authenticator.authenticate(reason: on ? "Lock About me with Face ID" : "Stop locking About me")
                    UserDefaults.standard.set(on, forKey: SettingsKey.aboutMeFaceID)
                    pageOn = on
                    return
                }
                if on {
                    // The prompt that turns the lock on is also its unlock, so the next login asks nothing.
                    try await lock.turnOn(reason: "Lock Kessik with Face ID")
                    UserDefaults.standard.set(true, forKey: SettingsKey.requireFaceID)
                    lockOn = true
                } else {
                    try await authenticator.authenticate(reason: "Stop locking Kessik with Face ID")
                    UserDefaults.standard.set(false, forKey: SettingsKey.requireFaceID)
                    lockOn = false
                    lock.turnedOff()
                }
            } catch LoginGate.Failure.canceled {
                // The toggle stays as it was.
            } catch {
                status = error.localizedDescription
            }
        }
    }
}

/// Settings > Security > SSH key: the phone's ed25519 or Secure Enclave key. The key type, the key, its
/// fingerprint and "Add to" stay in view. Copy, share, replace, import and delete are in the
/// "Manage key" menu. An imported key, ed25519 or ECDSA, takes the ed25519 kind's place.
private struct SSHKeyView: View {
    @Environment(MacLink.self) private var link
    @State private var kind = LoginKeyKind.current
    @State private var publicLine = PhoneKey.publicLine()
    @State private var status: String?
    @State private var installing = false
    @State private var confirmReplace = false
    @State private var confirmDelete = false
    @State private var importing = false

    var body: some View {
        CalmPage("SSH key") {
            CalmCard {
                KeyKindPicker(kind: $kind, keychainLabel: DeviceKey.label)
                    .onChange(of: kind) {
                        publicLine = PhoneKey.publicLine(kind)
                        status = nil
                    }
                if let publicLine {
                    CalmRow {
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(publicLine)
                                .font(Theme.mono)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(3)
                                .truncationMode(.middle)
                            if let fingerprint = KeyImport.fingerprint(ofLine: publicLine) {
                                Text(fingerprint)
                                    .font(.appCaption.monospaced())
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        .textSelection(.enabled)
                    }
                    CalmRow {
                        Button {
                            Task { await install(publicLine) }
                        } label: {
                            HStack {
                                Label("Add to \(link.host.hostname)", systemImage: "laptopcomputer.and.arrow.down")
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                if installing { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(link.state != .connected || installing)
                    }
                    CalmRow { manageMenu(publicLine) }
                } else {
                    CalmRow { Button("Generate SSH key", systemImage: "key") { generate() } }
                    if kind == .ed25519 {
                        CalmRow { Button("Import key", systemImage: "square.and.arrow.down") { importing = true } }
                    }
                }
            }
            CalmFootnote(status ?? footer)
        }
        .confirmationDialog("Replace the SSH key?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Replace key", role: .destructive) { generate() }
        } message: {
            Text("Macs that have the old key stop accepting it. Add the new key to them after this.")
        }
        .confirmationDialog("Delete the SSH key?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete key", role: .destructive) {
                PhoneKey.delete(kind)
                publicLine = nil
                status = nil
            }
        } message: {
            Text("The app then logs in with a password only. The old line stays in authorized_keys on the Mac until you remove it.")
        }
        .sheet(isPresented: $importing) {
            KeyImportSheet { line in
                publicLine = line
                status = "Imported. If the Mac does not have this key yet, tap Add to."
            }
        }
    }

    private func manageMenu(_ line: String) -> some View {
        Menu {
            Button("Copy public key", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = line
                status = "Copied. Add it to ~/.ssh/authorized_keys on the Mac."
            }
            ShareLink(item: line) { Label("Share public key", systemImage: "square.and.arrow.up") }
            Divider()
            Button("New key", systemImage: "arrow.triangle.2.circlepath") { confirmReplace = true }
            if kind == .ed25519 {
                Button("Import key", systemImage: "square.and.arrow.down") { importing = true }
            }
            Divider()
            Button("Delete key", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: {
            Label("Manage key", systemImage: "ellipsis.circle")
        }
    }

    private var footer: String {
        if publicLine == nil {
            if kind == .secureEnclave { return EnclaveKey.aboutText }
            return "An ed25519 key lets the app log in to the Mac without a password. The private key stays in this phone's Keychain."
        }
        if link.state != .connected {
            return "Connect in the Sessions tab to add the key to the Mac from here."
        }
        return kind == .secureEnclave ? "The app asks for Face ID, then tries this key before the password." : "The app tries this key before the password."
    }

    private func generate() {
        do {
            publicLine = try PhoneKey.generate(kind)
            status = nil
        } catch {
            status = error.localizedDescription
        }
    }

    private func install(_ line: String) async {
        installing = true
        defer { installing = false }
        do {
            _ = try await link.run(DeviceKey.installCommand(for: line))
            status = "Added to ~/.ssh/authorized_keys on \(link.host.hostname). The next login uses the key."
        } catch {
            status = "Could not add the key: \(SSHSession.message(for: error, host: link.host))"
        }
    }
}

/// Settings > Passwords: the Keychain switch and the button that forgets every saved password.
private struct PasswordsView: View {
    @AppStorage(SettingsKey.rememberPasswords) private var remember = true
    @State private var count = SavedPassword.count
    @State private var confirmForget = false

    var body: some View {
        CalmPage("Passwords") {
            CalmCard {
                CalmRow { Toggle("Save passwords in Keychain", isOn: $remember) }
                CalmRow {
                    Button("Forget saved passwords", role: .destructive) { confirmForget = true }
                        .disabled(count == 0)
                }
            }
            CalmFootnote(count == 0 ? "No saved passwords." : "\(count) saved password\(count == 1 ? "" : "s"). They stay on this phone and are not synced.")
        }
        .onAppear { count = SavedPassword.count }
        .confirmationDialog("Forget saved passwords?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget all", role: .destructive) {
                SavedPassword.removeAll()
                count = 0
            }
        }
    }
}
