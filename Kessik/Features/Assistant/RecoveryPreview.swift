#if DEBUG
import SwiftUI

/// A local, read-only walk through the recovery card. It never opens a bridge connection.
struct RecoveryPreview: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var result = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    Text("Offline sample. No job will start and no files will change.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Text("Add a sample line to NOTES.md")
                        .font(.appTitle3)
                        .foregroundStyle(Theme.textPrimary)
                    status
                    if step > 0 {
                        Button("Start over") { step = 0 }
                            .frame(minHeight: 44)
                    }
                }
                .padding(Theme.Space.l)
            }
            .background(Theme.background)
            .navigationTitle("Recovery preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(isPresented: $result) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        Label("Sample change", systemImage: "doc.text")
                            .font(.appHeadline)
                        Text(verbatim: "+ Offline sample 71.")
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(Theme.online)
                        Text("One job, one result. The original conversation was restored after an interruption.")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Space.l)
                }
                .background(Theme.background)
                .navigationTitle("NOTES.md")
            }
        }
    }

    private func activate() {
        if step < 2 { step += 1 } else { result = true }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            switch step {
            case 0:
                heading("clock", "Status pending", Theme.warning)
                Text("Check the mini again. This will not start a second job.")
                control("Check again", "arrow.clockwise")
            case 1:
                heading("bolt.fill", "Working", Theme.accent)
                Text("You can leave this chat. The mini will keep working.")
                control("Check again", "arrow.clockwise")
            default:
                heading("checkmark", "Ready for review", Theme.online)
                Text("The sample job finished. Its result is ready in the original thread.")
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Label("NOTES.md", systemImage: "doc.text")
                        .font(.appSubheadline.weight(.semibold))
                    Text(verbatim: "+ Offline sample 71.")
                        .font(.system(.footnote, design: .monospaced))
                }
                .padding(Theme.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                control("Open result", "arrow.right")
            }
        }
        .font(.appBody)
        .foregroundStyle(Theme.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .padding([.top, .horizontal], Theme.Space.l)
        .padding(.bottom, Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func heading(_ icon: String, _ status: String, _ tint: Color) -> some View {
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        return layout {
            Image(systemName: icon)
                .font(.appBody.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            VStack(alignment: .leading, spacing: 2) {
                Text(status).font(.appTitle3)
                Text("Mac mini · Job 71").font(.appFootnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func control(_ title: String, _ symbol: String) -> some View {
        Button(action: activate) {
            HStack(spacing: Theme.Space.s) {
                Text(title).font(.appHeadline)
                if !type.isAccessibilitySize {
                    Image(systemName: symbol).font(.appFootnote.weight(.bold))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.s)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Theme.surfaceRaised, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
#endif
