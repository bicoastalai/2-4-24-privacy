import SwiftUI

@main
struct TwoFourTwentyFourApp: App {
    @StateObject private var auth = AuthService.shared
    @StateObject private var game = GameService.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.isAuthenticated || auth.isGuest {
                    HomeView()
                        .environmentObject(auth)
                        .environmentObject(game)
                } else {
                    AuthView()
                        .environmentObject(auth)
                }
            }
            .animation(.easeInOut, value: auth.isAuthenticated || auth.isGuest)
        }
    }
}
