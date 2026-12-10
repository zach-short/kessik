import SwiftUI

/// Claude jobs the assistant handed off: working, waiting for you, done. Tap one to attach to its tmux session.
struct JobsView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var jobs: [Assistant.Job] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var launch: SessionLaunch?

    private var active: [Assistant.Job] { jobs.filter { ["approved", "started", "waiting"].contains($0.status) } }
    private var past: [Assistant.Job] { jobs.filter { !["approved", "started", "waiting"].contains($0.status) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                if let error { Notice.failure(error) }
                if loaded, jobs.isEmpty {
                    Text("No jobs yet. Ask the assistant for code work, such as \"update the UI on ezhomesteading\", and approve the card.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.l)
                        .card()
                }
                if !active.isEmpty { section("Now", active) }
                if !past.isEmpty { section("Earlier", past) }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
        }
        .background(Theme.background)
        .navigationTitle("Jobs")
        .refreshable { await load() }
        .task { await load() }
        .fullScreenCover(item: $launch, onDismiss: { Task { await load() } }) { launch in
            TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName)
        }
    }

    private func section(_ title: String, _ items: [Assistant.Job]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(title)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, job in
                    if index > 0 { Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l) }
                    row(job)
                }
            }
            .card()
        }
    }

    private func row(_ job: Assistant.Job) -> some View {
        Button {
            launch = SessionLaunch(command: Tmux.attachCommand(job.session), title: job.session, tmuxName: job.session)
        } label: {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text(job.repo)
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: Theme.Space.s)
                    JobStatus(status: job.status)
                }
                Text(job.task)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.s) {
                        chips(job)
                        Spacer(minLength: Theme.Space.s)
                        time(job)
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        chips(job)
                        time(job)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(job.status == "failed" || job.status == "approved")
    }

    @ViewBuilder
    private func chips(_ job: Assistant.Job) -> some View {
        Chip(text: "\(job.tier) · \(job.model)", icon: "cpu")
        Chip(text: job.session, icon: "terminal")
    }

    private func time(_ job: Assistant.Job) -> some View {
        Text(Assistant.shortTime(job.updatedAt))
            .font(.appCaption)
            .foregroundStyle(Theme.textTertiary)
    }

    private func load() async {
        guard let mac = store.activeMac else { return }
        do {
            jobs = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        loaded = true
    }
}
