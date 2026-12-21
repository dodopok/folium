import SwiftUI

extension View {
    /// Keeps the clock readable while covers scroll under it.
    func statusBarFade() -> some View {
        overlay(alignment: .top) {
            Color.clear
                .frame(height: 12)
                .background {
                    LinearGradient(
                        stops: [.init(color: .black.opacity(0.92), location: 0.6), .init(color: .clear, location: 1)],
                        startPoint: .top, endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .top)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
