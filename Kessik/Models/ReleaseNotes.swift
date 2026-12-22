import Foundation

/// What changed in each version. The notes are data, not code: `release-notes.json` at the root of
/// the repo is the one copy, bundled into the app and imported by the site (`site/src/pages/changelog.astro`),
/// so the two cannot disagree. `ReleaseNotesTests` holds the file to its shape.
enum ReleaseNotes {
    private static let resource = "release-notes"

    struct Release: Codable, Identifiable, Equatable {
        let version: String
        let date: String
        let headline: String
        let lead: String
        let changes: [Change]

        var id: String { version }

        var number: Version { Version(version) }

        var dayLabel: String {
            guard let day = Self.parser.date(from: date) else { return date }
            return Self.display.string(from: day)
        }

        private static let parser: DateFormatter = formatter("yyyy-MM-dd", locale: "en_US_POSIX")
        private static let display: DateFormatter = formatter("d MMMM yyyy", locale: "en_GB")

        private static func formatter(_ format: String, locale: String) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: locale)
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = format
            return formatter
        }
    }

    struct Change: Codable, Identifiable, Equatable {
        let kind: Kind
        let title: String
        let detail: String

        var id: String { title }
    }

    enum Kind: String, Codable, CaseIterable {
        case new
        case better
        case fixed

        var label: String {
            switch self {
            case .new: "New"
            case .better: "Better"
            case .fixed: "Fixed"
            }
        }
    }

    static var all: [Release] { loaded }

    static var current: Release? {
        guard let version = bundleVersion else { return nil }
        return loaded.first { $0.number == version }
    }

    static var bundleVersion: Version? {
        guard let string = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
              !string.isEmpty else { return nil }
        return Version(string)
    }

    static func decode(_ data: Data) throws -> [Release] {
        try JSONDecoder().decode(File.self, from: data).versions
    }

    private struct File: Codable {
        let versions: [Release]
    }

    private static let loaded: [Release] = {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let releases = try? decode(data) else { return [] }
        return releases
    }()
}

struct Version: Comparable, Hashable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    init(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
        major = parts.count > 0 ? parts[0] : 0
        minor = parts.count > 1 ? parts[1] : 0
        patch = parts.count > 2 ? parts[2] : 0
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: Version, rhs: Version) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}
