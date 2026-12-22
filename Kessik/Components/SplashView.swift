import Lottie
import SwiftUI

struct SplashView: View {
    var onFinish: () -> Void
    @State private var showName = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                LottieView(animation: .named("splash"))
                    .playing(loopMode: .playOnce)
                    .animationDidFinish { _ in onFinish() }
                    .resizable()
                    .frame(width: 220, height: 220)
                Text("kessik")
                    .font(.system(.subheadline, design: .monospaced).weight(.medium))
                    .tracking(3)
                    .foregroundStyle(Theme.textTertiary)
                    .opacity(showName ? 1 : 0)
                    .offset(y: -28)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onFinish)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeOut(duration: 0.4)) { showName = true }
        }
    }
}

#Preview {
    SplashView {}
}
