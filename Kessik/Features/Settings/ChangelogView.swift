import SwiftUI

/// Settings > Changelog: every version in `release-notes.json`, newest first. The site shows the
/// same file at kessik.com/changelog.
struct ChangelogView: View {
    private let releases = ReleaseNotes.all
    private let current = ReleaseNotes.bundleVersion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(lead)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, Theme.Space.xs)

                if releases.isEmpty {
                    Text("The notes for this build could not be read. kessik.com/changelog has them.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.l)
                        .card()
                } else {
                    ForEach(releases) { release in
                        SectionLabel("\(release.version) · \(release.dayLabel)")
                            .padding(.top, Theme.Space.m)
                        ReleaseCard(release: release, isCurrent: release.number == current)
                    }
                    Text("The same notes are at kessik.com/changelog.")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.top, Theme.Space.s)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.s)
            .padding(.bottom, Theme.Space.xl)
        }
        .background(Theme.background)
        .navigationTitle("Changelog")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Says which version this build is, and what it was about.
    private var lead: String {
        if let release = ReleaseNotes.current {
            return "You are on \(release.version). \(release.headline) Every version is below, newest first."
        }
        return "Each version of Kessik, newest first."
    }
}

private struct ReleaseCard: View {
    let release: ReleaseNotes.Release
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if isCurrent {
                    Label("This build", systemImage: "checkmark.circle.fill")
                        .font(.appCaption.weight(.semibold))
                        .foregroundStyle(Theme.online)
                }
                Text(release.headline)
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(release.lead)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)

            ForEach(release.changes) { change in
                Divider().overlay(Theme.stroke)
                ChangeRow(change: change)
            }
        }
        .card()
    }
}

/// The kind is a small label over the change, in the same style as the section labels.
private struct ChangeRow: View {
    let change: ReleaseNotes.Change

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            SectionLabel(change.kind.label)
                .accessibilityRemoveTraits(.isHeader)
            Text(change.title)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(change.detail)
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { ChangelogView() }
        .preferredColorScheme(.dark)
}
