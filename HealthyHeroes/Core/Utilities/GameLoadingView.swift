import SwiftUI

struct GameLoadingView: View {
    var body: some View {
        GeometryReader { proxy in
            DumplingLoader(size: max(0, min(220, min(proxy.size.width, proxy.size.height) - 32)))
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("loading.accessibility"))
        .accessibilityIdentifier("game-loading")
    }
}

struct GameLoadErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(message).multilineTextAlignment(.center)
            Button("Retry", action: retry)
                .buttonStyle(.borderedProminent)
                .tint(GameDesign.green)
                .frame(minHeight: 44)
        }
        .padding(24)
        .background(GameDesign.cream, in: RoundedRectangle(cornerRadius: 20))
        .padding(16)
    }
}
