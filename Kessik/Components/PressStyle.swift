import SwiftUI

extension View {
    func pressed(_ isPressed: Bool, scale: CGFloat = 0.97) -> some View {
        self
            .scaleEffect(isPressed ? scale : 1)
            .opacity(isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: isPressed)
    }
}

struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressed(configuration.isPressed, scale: scale)
    }
}

struct RowPressStyle: ButtonStyle {
    var shape: AnyShape = AnyShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))

    static func fill(isPressed: Bool) -> Color { isPressed ? Theme.surfaceRaised : Color.clear }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(shape)
            .background(Self.fill(isPressed: configuration.isPressed), in: shape)
            .animation(Theme.Motion.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    static func press(scale: CGFloat) -> PressStyle { PressStyle(scale: scale) }
}

extension ButtonStyle where Self == RowPressStyle {
    static var rowPress: RowPressStyle { RowPressStyle() }
    static func rowPress<S: Shape>(in shape: S) -> RowPressStyle { RowPressStyle(shape: AnyShape(shape)) }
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
