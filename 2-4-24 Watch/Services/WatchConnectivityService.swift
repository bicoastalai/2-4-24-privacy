import Foundation
import Combine
import WatchConnectivity
import TwoFourTwentyFour

/// Bridges game state between the iPhone app and the Watch via WatchConnectivity.
///
/// The iPhone sends a full WatchGameState dict over applicationContext on every meaningful
/// state change. The Watch receives it here and publishes via @Published for SwiftUI views.
@MainActor
final class WatchConnectivityService: NSObject, ObservableObject {
    static let shared = WatchConnectivityService()

    @Published var gameState: WatchGameState?
    @Published var myDice: [Die] = Array(repeating: Die(), count: 6)
    @Published var rollCount = 0
    @Published var isBanked = false

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: - Sending (Watch → iPhone)

    func sendRoll(dice: [Die], rollCount: Int) {
        guard WCSession.default.isReachable else { return }
        let payload: [String: Any] = [
            "action": "roll",
            "dice": (try? JSONEncoder().encode(dice)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]",
            "rollCount": rollCount
        ]
        WCSession.default.sendMessage(payload, replyHandler: nil)
    }

    func sendBank(dice: [Die], score: Int, qualified: Bool) {
        guard WCSession.default.isReachable else { return }
        let payload: [String: Any] = [
            "action": "bank",
            "dice": (try? JSONEncoder().encode(dice)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]",
            "score": score,
            "qualified": qualified
        ]
        WCSession.default.sendMessage(payload, replyHandler: nil)
    }
}

// MARK: - WCSessionDelegate

extension WatchConnectivityService: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            guard let data = applicationContext["gameState"] as? Data,
                  let state = try? JSONDecoder().decode(WatchGameState.self, from: data) else { return }
            self.gameState = state
            self.myDice = state.myDice
            self.rollCount = state.rollCount
            self.isBanked = state.isBanked
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            if let stateData = message["gameState"] as? Data,
               let state = try? JSONDecoder().decode(WatchGameState.self, from: stateData) {
                self.gameState = state
                self.myDice = state.myDice
            }
        }
    }
}

// MARK: - Watch Game State DTO

/// Lightweight game snapshot sent from iPhone to Watch.
struct WatchGameState: Codable {
    let gameId: UUID
    let roomCode: String
    let roundNumber: Int
    let myDice: [Die]
    let rollCount: Int
    let isBanked: Bool
    let opponentsBanked: Int
    let totalPlayers: Int
}
