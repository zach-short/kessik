import SwiftUI

struct KeyKindPicker: View {
    @Binding var kind: LoginKeyKind
    var keychainLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CalmPickerRow("Key type", selection: Binding(get: { kind }, set: pick)) {
                ForEach(LoginKeyKind.allCases) { option in
                    Text(option == .ed25519 ? keychainLabel : option.label).tag(option)
                }
            }
            .disabled(!EnclaveKey.isAvailable)
            if !EnclaveKey.isAvailable {
                Hairline()
                CalmRow {
                    Text("This device has no Secure Enclave, so the app uses the key in the Keychain.")
                        .font(.appCaption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func pick(_ new: LoginKeyKind) {
        UserDefaults.standard.set(new.rawValue, forKey: SettingsKey.loginKeyKind)
        kind = new
    }
}
