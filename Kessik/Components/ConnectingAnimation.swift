import Lottie
import SwiftUI

/// A key and a padlock with coral packets moving between them. Show it only while a login is in
/// progress; it loops for as long as it is on screen.
struct ConnectingAnimation: View {
    var body: some View {
        LottieView(animation: .named("connecting"))
            .playbackMode(.playing(.fromProgress(nil, toProgress: 1, loopMode: .loop)))
            .resizable()
            .frame(width: 216, height: 72)
            .accessibilityHidden(true)
    }
}

#Preview {
    ConnectingAnimation()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
}
