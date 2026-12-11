import SwiftUI

/// Settings > Tabs > Assistant: turns the tab on and checks the connection. The Mac user is under Advanced.
struct AssistantSection: View {
    @Environment(AssistantLink.self) private var assistant
    @Environment(AppStore.self) private var store
    @AppStorage(SettingsKey.assistantEnabled) private var enabled = false
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var checking = false
    @State private var result: String?
    @State private var advanced = false

    var body: some View {
        Group {
            SectionLabel("Assistant")
            CalmCard {
                CalmRow { Toggle("Assistant tab", isOn: $enabled) }
                if enabled {
                    CalmDisclosure("Advanced", expanded: $advanced) {
                        CalmFieldRow(label: "Mac user agent", prompt: "agent", text: $user)
                    }
                }
            }
            if enabled {
                Button {
                    Task { await check() }
                } label: {
                    HStack {
                        Text("Check connection")
                        if checking { ProgressView().controlSize(.small) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.calmPrimary)
                .disabled(checking || store.activeMac == nil)
            }
            CalmFootnote(result ?? "A local assistant on your Mac. Chats and facts stay on the Mac.")
        }
        .onChange(of: user) { assistant.disconnect() }
    }

    private func check() async {
        guard let mac = store.activeMac else { return }
        checking = true
        defer { checking = false }
        do {
            _ = try await assistant.call(AssistantReply.Ping.self, to: mac, user: user, "ping")
            result = "The assistant runs on Mac."
        } catch {
            result = "The assistant is not set up on Mac."
        }
    }
}
