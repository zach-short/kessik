import SwiftUI
import UIKit

struct MenuOptionBar: View {
    let menu: ClaudeMenu
    let choose: @MainActor (ClaudeMenu.Option) -> Void
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(menu.options) { option in
                    Button {
                        if hapticsEnabled { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                        choose(option)
                    } label: {
                        chip(option)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Option \(option.number), \(option.label)")
                }
            }
            .padding(.horizontal, Theme.Space.m)
        }
        .padding(.bottom, Theme.Space.s)
    }

    private func chip(_ option: ClaudeMenu.Option) -> some View {
        HStack(spacing: Theme.Space.s) {
            Text("\(option.number)")
                .font(.appCaption.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.background)
                .frame(width: 20, height: 20)
                .background(Theme.accent, in: Circle())
            Text(Self.short(option.label))
                .font(.appSubheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, 6)
        .padding(.trailing, Theme.Space.m)
        .frame(minHeight: 32)
        .background(Theme.surfaceRaised, in: Capsule())
        .overlay(Capsule().strokeBorder(option.number == menu.cursor ? Theme.accent.opacity(0.7) : .clear))
    }

    private static func short(_ label: String) -> String {
        label.count > 34 ? label.prefix(33).trimmingCharacters(in: .whitespaces) + "…" : label
    }
}

struct LatestOutputButton: View {
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            Label("Latest", systemImage: "arrow.down")
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, Theme.Space.m)
                .frame(minHeight: 36)
                .background(Theme.background, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.stroke))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to latest output")
        .padding(Theme.Space.m)
    }
}
