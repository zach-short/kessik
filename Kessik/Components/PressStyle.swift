import SwiftUI

extension View {
    /// The shared pressed look: a small scale and a dim, on the quick spring.
    func pressed(_ isPressed: Bool, scale: CGFloat = 0.97) -> some View {
        self
            .scaleEffect(isPressed ? scale : 1)
            .opacity(isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: isPressed)
    }
}

/// The one press style for a button that has its own shape. Round floating buttons use
/// `scale: 0.92`, remote keys `0.94`.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressed(configuration.isPressed, scale: scale)
    }
}

/// For a tappable row: the row background lifts to `surfaceRaised` under the finger. Inside a
/// `List`, use the system row highlight instead.
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.surfaceRaised : Color.clear)
            .animation(Theme.Motion.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    static func press(scale: CGFloat) -> PressStyle { PressStyle(scale: scale) }
}

extension ButtonStyle where Self == RowPressStyle {
    static var rowPress: RowPressStyle { RowPressStyle() }
}

#Preview {
    VStack(spacing: Theme.Space.l) {
        Button("Press me") {}.buttonStyle(.press).padding().card()
        Button("Round") {}
            .buttonStyle(.press(scale: 0.92))
            .padding()
            .background(Theme.surfaceRaised, in: Circle())
        Button { } label: { Text("A row").frame(maxWidth: .infinity, alignment: .leading).padding() }
            .buttonStyle(.rowPress)
    }
    .padding()
    .background(Theme.background)
}
