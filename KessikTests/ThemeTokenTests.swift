import SwiftUI
import UIKit
import XCTest
@testable import Kessik

final class ThemeTokenTests: XCTestCase {
    func testToastToneChoosesTheHaptic() {
        XCTAssertEqual(ToastMessage.Tone.success.feedback, SensoryFeedback.success)
        XCTAssertEqual(ToastMessage.Tone.error.feedback, SensoryFeedback.error)
    }

    func testRadiusValues() {
        XCTAssertEqual(Theme.Radius.chip, 8)
        XCTAssertEqual(Theme.Radius.control, 12)
        XCTAssertEqual(Theme.Radius.card, 20)
        XCTAssertEqual(Theme.Radius.sheet, 28)
        XCTAssertEqual(Theme.corner, Theme.Radius.card)
        XCTAssertEqual(Theme.cornerSmall, Theme.Radius.control)
    }

    func testTertiaryTextPassesContrastInBothThemes() {
        for style in [UIUserInterfaceStyle.dark, .light] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let background = rgba(Theme.uiBackground.resolvedColor(with: traits))
            let text = rgba(Theme.uiTextTertiary.resolvedColor(with: traits))
            let blended = (0..<3).map { text[$0] * text[3] + background[$0] * (1 - text[3]) }
            XCTAssertGreaterThanOrEqual(contrast(blended, background), 4.5, "style \(style.rawValue)")
        }
    }

    func testSecondaryTextPassesContrastAndBeatsTertiary() {
        for style in [UIUserInterfaceStyle.dark, .light] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let background = rgba(Theme.uiBackground.resolvedColor(with: traits))
            func blended(_ color: UIColor) -> [Double] {
                let text = rgba(color.resolvedColor(with: traits))
                return (0..<3).map { text[$0] * text[3] + background[$0] * (1 - text[3]) }
            }
            let secondary = contrast(blended(Theme.uiTextSecondary), background)
            let tertiary = contrast(blended(Theme.uiTextTertiary), background)
            XCTAssertGreaterThanOrEqual(secondary, 4.5, "style \(style.rawValue)")
            XCTAssertGreaterThan(secondary, tertiary, "style \(style.rawValue)")
        }
    }

    func testToastDuration() {
        XCTAssertEqual(ToastMessage(text: "a").seconds(voiceOver: false), 3)
        XCTAssertEqual(ToastMessage(text: "a", action: ToastAction(title: "Undo") {}).seconds(voiceOver: false), 5)
        XCTAssertEqual(ToastMessage(text: "a", duration: 2).seconds(voiceOver: false), 2)
        XCTAssertEqual(ToastMessage(text: "a").seconds(voiceOver: true), 6)
    }

    func testToastActionRuns() {
        var ran = false
        let message = ToastMessage(text: "a", action: ToastAction(title: "Undo") { ran = true })
        message.action?.run()
        XCTAssertTrue(ran)
        XCTAssertEqual(message.action?.title, "Undo")
    }

    func testRowPressFillAndShape() {
        XCTAssertEqual(RowPressStyle.fill(isPressed: false), Color.clear)
        XCTAssertEqual(RowPressStyle.fill(isPressed: true), Theme.surfaceRaised)
        _ = RowPressStyle()
        _ = RowPressStyle(shape: AnyShape(Capsule()))
    }

    private func rgba(_ color: UIColor) -> [Double] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a].map(Double.init)
    }

    private func luminance(_ c: [Double]) -> Double {
        let l = c.prefix(3).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
    }

    private func contrast(_ a: [Double], _ b: [Double]) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
