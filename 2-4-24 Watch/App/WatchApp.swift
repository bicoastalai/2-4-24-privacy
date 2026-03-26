import SwiftUI
import WatchKit

@main
struct TwoFourTwentyFourWatchApp: App {
    @StateObject private var connectivity = WatchConnectivityService.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if connectivity.gameState != nil {
                    WatchGameView()
                        .environmentObject(connectivity)
                } else {
                    WatchIdleView()
                        .environmentObject(connectivity)
                }
            }
        }
    }
}

struct WatchIdleView: View {
    @EnvironmentObject private var connectivity: WatchConnectivityService

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "dice.fill")
                .font(.largeTitle)
                .foregroundColor(.white.opacity(0.3))
            Text("2-4-24")
                .font(.headline)
                .foregroundColor(.white)
            Text("Open the iPhone app\nto start a game")
                .font(.caption2)
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
    }
}
