import SwiftUI

/// The Mac form's jump host fields, folded away until opened. Empty fields mean no jump host.
struct JumpHostFields: View {
    @Binding var draft: JumpHostDraft
    /// True when the Keychain already holds a password for the jump host as typed.
    var hasSavedPassword: Bool
    @State private var expanded = false

    var body: some View {
        CalmDisclosure("Jump host", value: draft.jump?.address ?? "None", expanded: $expanded) {
            CalmFieldRow(label: "Hostname", prompt: "jump.example.com", text: $draft.hostname, keyboard: .URL)
            CalmFieldRow(label: "Port", prompt: "22", text: $draft.port, keyboard: .numberPad)
            CalmFieldRow(label: "Username", prompt: "user on the jump host", text: $draft.username)
            CalmFieldRow(label: "Password", prompt: hasSavedPassword ? "Saved" : "Optional",
                         text: $draft.password, secure: true)
        }
    }
}
