import SwiftUI

struct MiniActivity: View {
    let store: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [MiniEvent] = []
    @State private var lastRead: Date?
    @State private var failure: String?
    @State private var loading = false
    @State private var revision = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Task activity on mini").font(.title2.bold())
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button("Refresh") { revision += 1 }.keyboardShortcut("r").disabled(loading)
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Latest shared event for each job. A stopped session does not verify a result. Open Tasks on iPhone for approvals and notes.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let failure { Label(failure, systemImage: "exclamationmark.triangle") }
            if let lastRead {
                Text("Snapshot from \(lastRead.formatted(date: .abbreviated, time: .standard))").font(.callout)
                if rows.isEmpty { Text("The mini has no recent job events.") }
            }
            List(rows) { event in
                HStack {
                    Text("Job \(event.id)").fontWeight(.medium).frame(width: 90, alignment: .leading)
                    Text(event.label)
                    Spacer()
                    Text(event.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                }.padding(.vertical, 6)
            }
        }
        .padding(24).frame(width: 580, height: 475).background(Color(nsColor: .windowBackgroundColor))
        .task(id: revision) {
            loading = true
            defer { loading = false }
            do {
                rows = try await store.events()
                lastRead = Date()
                failure = nil
            } catch { failure = "Cannot read events. Any previous snapshot may be out of date." }
        }
    }
}
