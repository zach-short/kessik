import SwiftUI
import AVFAudio

extension ChatProfiles {
    func key(_ repo: String?) -> String { repo.map { "project." + $0 } ?? "primary" }

    func name(_ repo: String?) -> String {
        let value = names[key(repo)]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? repo ?? "Kessik" : value
    }

    func accessory(_ repo: String?) -> String? { accessories[key(repo)] }

    func shuffle(_ repo: String?) {
        let current = profile(repo)
        guard let mark = AgentMarkStyle.allCases.filter({ $0 != current.style }).randomElement(),
              let tone = ChatTone.allCases.filter({ $0 != current.tone }).randomElement() else { return }
        select(mark, repo: repo, tone: tone)
    }

    var displayScene: TideScene {
        guard rotateDaily else { return scene }
        let choices = TideScene.allCases.filter { $0 != .plain }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: today) ?? 0
        return choices[day % choices.count]
    }
}

struct PersonalChoices: View {
    @Environment(ChatProfiles.self) private var profiles
    @AppStorage(FinishSound.key) private var sound = FinishSound.off
    @State private var icon = UIApplication.shared.alternateIconName ?? "Original"
    @State private var iconError = false
    let repo: String?

    private let extras = [("None", "nosign"), ("Crown", "crown.fill"), ("Star", "star.fill"),
                          ("Heart", "heart.fill"), ("Sparkles", "sparkles")]

    var body: some View {
        let key = profiles.key(repo)
        VStack(spacing: 12) {
            HStack {
                Text(repo == nil ? "Agent name" : "Nickname")
                TextField(repo ?? "Kessik", text: Binding(
                    get: { profiles.names[key] ?? "" },
                    set: { profiles.names[key] = $0.isEmpty ? nil : String($0.prefix(28)) }
                ))
                .accessibilityLabel(repo == nil ? "Agent name" : "Project nickname")
                .multilineTextAlignment(.trailing)
                .submitLabel(.done)
                if profiles.names[key] != nil {
                    Button("Clear name", systemImage: "xmark.circle.fill") { profiles.names[key] = nil }
                        .labelStyle(.iconOnly)
                }
            }
            .frame(minHeight: 44)
            Divider()
            HStack {
                ForEach(extras, id: \.0) { name, symbol in
                    let value: String? = name == "None" ? nil : symbol
                    let selected = profiles.accessory(repo) == value
                    Button {
                        profiles.accessories[key] = value
                    } label: {
                        Image(systemName: symbol)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? profiles.profile(repo).accent.opacity(0.16) : .clear, in: Circle())
                    }
                    .accessibilityLabel(name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if repo == nil {
                Divider()
                HStack {
                    Text("Completion sound")
                    Spacer()
                    Picker("Completion sound", selection: $sound) {
                        ForEach(FinishSound.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .onChange(of: sound) { _, new in new.play() }
                }
                if UIApplication.shared.supportsAlternateIcons {
                    Divider()
                    Menu {
                        ForEach(["Original", "Orb", "Pulse", "Pixel"], id: \.self) { choice in
                            Button {
                                guard choice != icon else { return }
                                UIApplication.shared.setAlternateIconName(choice == "Original" ? nil : choice) { error in
                                    Task { @MainActor in
                                        iconError = error != nil
                                        icon = UIApplication.shared.alternateIconName ?? "Original"
                                    }
                                }
                            } label: {
                                if choice == icon { Label(choice, systemImage: "checkmark") }
                                else { Text(choice) }
                            }
                        }
                    } label: {
                        HStack {
                            Text("App icon").foregroundStyle(.primary)
                            Spacer()
                            Text(icon)
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }
                        .frame(minHeight: 44)
                    }
                    .alert("Could not change the app icon", isPresented: $iconError) {
                        Button("OK", role: .cancel) {}
                    }
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, 20)
    }
}

/// Only an observed transition on the same account can trigger feedback.
struct CompletionTracker {
    private var account: AssistantListAccount?
    private var active = Set<Int>()

    mutating func observe(_ jobs: [Assistant.Job], account source: AssistantListAccount) -> String? {
        defer {
            account = source
            active = Set(jobs.filter { ["started", "approved", "waiting"].contains($0.status) }.map(\.id))
        }
        guard account == source else { return nil }
        return jobs.first { active.contains($0.id) && $0.status == "finished" && $0.archivedAt == nil }?.repo
    }
}

enum FinishSound: String, CaseIterable {
    case off = "Off", chime = "Chime", tap = "Wood", chirp = "Chirp"
    static let key = "appearance.finishSound"
    @MainActor private static var player: AVAudioPlayer?

    @MainActor static func playSelection() {
        (FinishSound(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .off).play()
    }

    @MainActor func play() {
        Self.player?.stop()
        guard self != .off, let url = Bundle.main.url(forResource: rawValue, withExtension: "wav") else { return }
        Self.player = try? AVAudioPlayer(contentsOf: url)
        Self.player?.play()
    }
}

extension View {
    func adornment(_ symbol: String?, color: Color) -> some View {
        overlay(alignment: .topTrailing) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
                    .shadow(color: Theme.background, radius: 1).offset(x: 3, y: -3)
                    .accessibilityHidden(true).allowsHitTesting(false)
            }
        }
    }

    func personalMark(_ profiles: ChatProfiles, repo: String?) -> some View {
        let profile = profiles.profile(repo)
        return adornment(profiles.accessory(repo), color: profile.accent)
            .modifier(MarkReaction(style: profile.style, profiles: profiles, repo: repo))
    }
}

private struct MarkReaction: ViewModifier {
    @Environment(\.accessibilityReduceMotion) var reduced
    let style: AgentMarkStyle
    let profiles: ChatProfiles
    let repo: String?
    @State private var pulse = 0

    func body(content: Content) -> some View {
        let accent = profiles.profile(repo).accent
        return content.keyframeAnimator(initialValue: 0.0, trigger: pulse) { mark, amount in
            let turn = style == .orbit ? 180.0 : style == .bloom ? 30.0 : style == .tern ? -18.0 : 0.0
            mark
                .scaleEffect(x: 1 + (style == .pulse || style == .bloom ? 0.24 : 0) * amount,
                             y: 1 + (style == .orb ? -0.48 : style == .sprig ? 0.28 : 0) * amount)
                .rotationEffect(.degrees(turn * amount))
                .offset(y: style == .prompt || style == .tern ? -6 * amount : 0)
                .overlay(alignment: .topTrailing) {
                    if style == .pixel || style == .sprig {
                        Image(systemName: style == .sprig ? "leaf.fill" : "sparkles")
                            .font(.caption).foregroundStyle(accent)
                            .opacity(amount).offset(x: 5, y: -9 * amount).accessibilityHidden(true)
                    }
                }
        } keyframes: { _ in
            CubicKeyframe(1.0, duration: 0.22)
            CubicKeyframe(0.0, duration: 0.36)
        }
        .onChange(of: profiles.completion) {
            if !reduced && (repo == nil || repo == profiles.completionRepo) { pulse += 1 }
        }
    }
}

struct SeasonalDetails: View {
    let date: Date
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let month = Calendar(identifier: .gregorian).component(.month, from: date)
        let autumn = (9...11).contains(month)
        let summer = (6...8).contains(month)
        TimelineView(.animation(minimumInterval: 1 / 12, paused: lowPower)) { tick in
            Canvas { context, size in
                guard !lowPower else { return }
                let time = tick.date.timeIntervalSinceReferenceDate
                for i in 0..<4 {
                    let phase = (time + Double(i) * 2).truncatingRemainder(dividingBy: 24) / 9
                    guard phase < 1 else { continue }
                    let x = size.width * (0.16 + 0.22 * Double(i) + 0.04 * sin(phase * 7))
                    let y = size.height * (summer ? 0.72 - phase * 0.22 : 0.24 + phase * 0.51)
                    context.opacity = sin(phase * .pi) * 0.78
                    if autumn {
                        context.draw(Text(Image(systemName: "leaf.fill")).font(.system(size: 9))
                            .foregroundColor(.orange), at: CGPoint(x: x, y: y))
                    } else {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)),
                                     with: .color(summer ? .yellow : month >= 3 && month <= 5 ? .pink : .white))
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}
