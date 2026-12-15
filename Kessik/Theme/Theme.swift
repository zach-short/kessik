import SwiftUI
import UIKit

/// Low-contrast surfaces with one warm accent. Raycast-inspired, not copied.
/// Each color has a dark and a light value. The UIKit `ui*` values resolve per trait, so a
/// view that reads them follows the theme in use without a rebuild.
enum Theme {
    #if KESSIK_HOME
    static let uiBackground = adaptive(light: rgb(0.98, 0.977, 0.961), dark: rgb(0.09, 0.11, 0.14))
    #else
    static let uiBackground = adaptive(light: gray(0.965), dark: rgb(0.047, 0.047, 0.055))
    #endif
    static let background = Color(uiColor: uiBackground)
    static let surface = Color(uiColor: adaptive(light: black(0.04), dark: white(0.06)))
    static let uiSurfaceRaised = adaptive(light: black(0.07), dark: white(0.10))
    static let surfaceRaised = Color(uiColor: uiSurfaceRaised)
    static let stroke = Color(uiColor: adaptive(light: black(0.1), dark: white(0.08)))
    /// The hairline on a card. Light mode only: in dark mode the raised fill is the edge.
    static let cardStroke = Color(uiColor: adaptive(light: black(0.1), dark: .clear))

    static let uiTextPrimary = adaptive(light: black(0.9), dark: white(0.94))
    static let textPrimary = Color(uiColor: uiTextPrimary)
    static let uiTextSecondary = adaptive(light: black(0.64), dark: white(0.62))
    static let textSecondary = Color(uiColor: uiTextSecondary)
    /// Real text in a quiet role (times, hints, empty lines). At least 4.5 to 1 on `background`.
    static let uiTextTertiary = adaptive(light: black(0.58), dark: white(0.50))
    static let textTertiary = Color(uiColor: uiTextTertiary)
    /// Marks that are not text: chevrons, unselected rings, separators. The old tertiary value.
    static let textQuaternary = Color(uiColor: adaptive(light: black(0.38), dark: white(0.35)))

    /// Text in the terminal. A little softer than `uiTextPrimary`, as on the dark theme.
    static let uiTerminalText = adaptive(light: gray(0.1), dark: gray(0.92))

    static let uiAccent = adaptive(light: rgb(0.85, 0.25, 0.23), dark: rgb(1.0, 0.38, 0.36))
    static let accent = Color(uiColor: uiAccent)
    static let online = Color(uiColor: adaptive(light: rgb(0.1, 0.6, 0.32), dark: rgb(0.24, 0.86, 0.52)))
    static let warning = Color(uiColor: adaptive(light: rgb(0.8, 0.5, 0.0), dark: rgb(1.0, 0.76, 0.28)))
    /// Errors. Orange-red, apart from the accent red of the primary button (item 81).
    static let danger = Color(uiColor: adaptive(light: rgb(0.80, 0.30, 0.05), dark: rgb(1.0, 0.55, 0.30)))
    static let offline = Color(uiColor: adaptive(light: black(0.3), dark: white(0.3)))
    /// The dim layer behind a drawer or another panel that slides over the screen.
    static let scrim = Color(uiColor: adaptive(light: black(0.25), dark: black(0.55)))

    /// The four corner radii, all drawn with `style: .continuous`. Pills and buttons use `Capsule`.
    /// The inner radius of a nested shape is the outer radius minus the padding, floor 8. On
    /// iOS 26 a nested shape can use `ConcentricRectangle()` with `.containerShape(...)` on the
    /// card instead; that is not applied yet.
    enum Radius {
        static let chip: CGFloat = 8
        static let control: CGFloat = 12
        /// Cards, fields, tiles and bubbles.
        static let card: CGFloat = 20
        static let sheet: CGFloat = 28
    }
    /// Old names, kept so no other file breaks.
    static let corner: CGFloat = Radius.card
    static let cornerSmall: CGFloat = Radius.control

    /// The motion scale. Use these in place of a bare `withAnimation { }`.
    enum Motion {
        static let quick = Animation.snappy(duration: 0.2)
        static let standard = Animation.snappy(duration: 0.3)
        static let settle = Animation.spring(duration: 0.45, bounce: 0.18)
        static let fade = Animation.easeOut(duration: 0.18)
    }

    /// The one spacing scale. Screen margin and card padding are `l`, the gap between cards is
    /// `m`, the gap between sections is `xl`.
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }
    /// Hostnames, paths and other short mono labels, in the font picked in Settings.
    static var mono: Font { MonoFont.current.font(.footnote) }

    /// Picks `light` or `dark` from the trait collection in use.
    private static func adaptive(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    private static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1)
    }

    private static func gray(_ value: CGFloat) -> UIColor { UIColor(white: value, alpha: 1) }
    private static func white(_ alpha: CGFloat) -> UIColor { UIColor(white: 1, alpha: alpha) }
    private static func black(_ alpha: CGFloat) -> UIColor { UIColor(white: 0, alpha: alpha) }
}

#if KESSIK_HOME
/// Conversation roles. Layout follows the reading order, not the selected project color.
/// See docs/design/design-system.md for ownership of controls and their system behavior.
enum QuietStyle {
    static let inset: CGFloat = 20
    static let bubbleInset: CGFloat = 15
    static let bubbleVertical: CGFloat = 11
    static let corner = Theme.Radius.card
    static let tail: CGFloat = 6
    static let turnGap: CGFloat = 26
    static let replyGap: CGFloat = 18
    static let target: CGFloat = 44
    static let ownerFill = Color.primary.opacity(0.055)
    static let composerFill = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 0.16, alpha: 1) : .white
    })
    static var identity: Font { .system(.title2, design: .serif) }

    /// Keep the hue of the selected profile. Darken small action text on light paper.
    static func accent(_ color: Color) -> Color {
        let base = UIColor(color)
        return Color(uiColor: UIColor { traits in
            let value = base.resolvedColor(with: traits)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard value.getRed(&r, green: &g, blue: &b, alpha: &a) else { return .label }
            let dark = traits.userInterfaceStyle == .dark
            let mix: CGFloat = dark ? 0.28 : 0.22
            func toned(_ component: CGFloat) -> CGFloat { component * (1 - mix) + (dark ? mix : 0) }
            return UIColor(red: toned(r), green: toned(g), blue: toned(b), alpha: a)
        })
    }
}
#endif

/// The app theme, set in Settings. `system` follows iOS. The default is dark, as before the
/// light theme existed.
enum AppAppearance: String, CaseIterable, Identifiable {
    case dark, light, system

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .system: "System"
        }
    }

    /// Nil lets iOS decide.
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

/// The one card. A `tint` colors the stroke and adds a faint wash of the same color, for the
/// few cards that ask for an action, such as a proposed hand-off.
struct CardBackground: ViewModifier {
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        content
            .background {
                shape.fill(Theme.surface)
                if let tint { shape.fill(tint.opacity(0.06)) }
            }
            .overlay(shape.strokeBorder(tint.map { $0.opacity(0.45) } ?? Theme.cardStroke))
    }
}

extension View {
    func card(tint: Color? = nil) -> some View { modifier(CardBackground(tint: tint)) }

    /// The shadow of a floating part on iOS 17 and 18. On iOS 26 the glass effect has its own.
    func floatingShadow() -> some View { shadow(color: .black.opacity(0.28), radius: 16, y: 6) }
}

/// The one filled button: an accent capsule with the label in white. A card or a sheet holds at
/// most one. The label wraps at accessibility sizes, so it never clips.
struct CalmPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appBody.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(isEnabled ? Color.white : Theme.textTertiary)
            .padding(.vertical, Theme.Space.m)
            .padding(.horizontal, Theme.Space.l)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isEnabled ? Theme.accent : Theme.surfaceRaised, in: Capsule())
            .contentShape(Capsule())
            .pressed(configuration.isPressed)
    }
}

/// Every other action: plain text in the primary text color, with no fill and no accent. The
/// label wraps at accessibility sizes.
struct CalmPlainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appBody.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(isEnabled ? Theme.textPrimary : Theme.textTertiary)
            .padding(.vertical, Theme.Space.s)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .pressed(configuration.isPressed, scale: 0.98)
    }
}

extension ButtonStyle where Self == CalmPrimaryButtonStyle {
    static var calmPrimary: CalmPrimaryButtonStyle { CalmPrimaryButtonStyle() }
}

extension ButtonStyle where Self == CalmPlainButtonStyle {
    static var calmPlain: CalmPlainButtonStyle { CalmPlainButtonStyle() }
}

/// The app's text face: Outfit, bundled under Resources/Fonts (one variable file for every weight).
/// Each style keeps the system size at the default Dynamic Type size and scales with it.
/// The terminal and the mono labels keep `MonoFont`.
enum AppFont {
    static let family = "Outfit"

    static func font(_ style: Font.TextStyle) -> Font {
        FontLibrary.registerOnce()
        return .custom(family, size: size(style), relativeTo: style)
    }

    static func uiFont(_ style: UIFont.TextStyle, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        FontLibrary.registerOnce()
        let descriptor = UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue]])
        return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: size))
    }

    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }

    /// Navigation bar titles in Outfit. Call once at launch.
    static func styleBars() {
        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = [.font: uiFont(.headline, size: 17, weight: .semibold)]
        bar.largeTitleTextAttributes = [.font: uiFont(.largeTitle, size: 34, weight: .bold)]
    }
}

extension Font {
    // Outfit for titles and headlines. The system face for text. Bold for titles, semibold for
    // row titles and buttons, regular for the rest.
    static var appLargeTitle: Font { AppFont.font(.largeTitle).weight(.bold) }
    static var appTitle: Font { AppFont.font(.title).weight(.bold) }
    static var appTitle2: Font { AppFont.font(.title2).weight(.bold) }
    static var appTitle3: Font { AppFont.font(.title3).weight(.semibold) }
    static var appHeadline: Font { AppFont.font(.headline).weight(.semibold) }
    static var appSubheadline: Font { .subheadline }
    static var appBody: Font { .body }
    static var appCallout: Font { .callout }
    static var appFootnote: Font { .footnote }
    static var appCaption: Font { .caption }
    static var appCaption2: Font { .caption2 }
}
