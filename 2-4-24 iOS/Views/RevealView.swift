import SwiftUI
import TwoFourTwentyFour

struct RevealView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var gameService: GameService

    @State private var flippedCards: Set<UUID> = []
    @State private var allFlipped = false
    @State private var roundWinnerId: UUID?
    @State private var navigateToLeaderboard = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 28) {
                Text("Round \(gameService.currentGame?.currentRound ?? 1)")
                    .font(.title2.bold())
                    .foregroundColor(.white)

                scoreGrid

                if allFlipped {
                    winnerBanner
                        .transition(.scale.combined(with: .opacity))

                    Button {
                        Task { await advanceRound() }
                    } label: {
                        Text(isMatchOver ? "See Scoreboard" : "Next Round")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(14)
                    }
                    .padding(.horizontal)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding()
        }
        .navigationBarBackButtonHidden()
        .navigationDestination(isPresented: $navigateToLeaderboard) {
            LeaderboardView()
                .environmentObject(auth)
                .environmentObject(gameService)
        }
        .task { await runRevealSequence() }
    }

    // MARK: - Score Grid

    private var scoreGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
            ForEach(gameService.turns) { turn in
                ScoreCard(
                    turn: turn,
                    displayName: gameService.playerProfiles[turn.playerId]?.displayName ?? "Player",
                    isWinner: turn.playerId == roundWinnerId,
                    isFlipped: flippedCards.contains(turn.id)
                )
            }
        }
        .padding(.horizontal)
    }

    // MARK: - Winner Banner

    private var winnerBanner: some View {
        VStack(spacing: 4) {
            if let winnerId = roundWinnerId,
               let name = gameService.playerProfiles[winnerId]?.displayName {
                Text("\(name) wins the round!")
                    .font(.title3.bold())
                    .foregroundColor(.white)
            } else {
                Text("No qualifier — no winner")
                    .font(.title3.bold())
                    .foregroundColor(.orange)
            }
        }
    }

    // MARK: - Logic

    private var isMatchOver: Bool {
        guard let game = gameService.currentGame else { return false }
        let target = (game.roundFormat + 1) / 2
        return gameService.players.contains(where: { $0.roundWins >= target })
    }

    private func runRevealSequence() async {
        // Brief dramatic pause before flipping
        try? await Task.sleep(for: .milliseconds(600))

        for turn in gameService.turns {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) {
                _ = flippedCards.insert(turn.id)
            }
            try? await Task.sleep(for: .milliseconds(300))
        }

        withAnimation(.spring()) { allFlipped = true }

        // Determine round winner
        let qualified = gameService.turns.filter { $0.qualified == true }
        roundWinnerId = qualified.max(by: { ($0.finalScore ?? 0) < ($1.finalScore ?? 0) })?.playerId

        try? await gameService.resolveRound()
    }

    private func advanceRound() async {
        if isMatchOver {
            navigateToLeaderboard = true
        } else if let game = gameService.currentGame {
            try? await gameService.startNewRound(
                gameId: game.id,
                roundNumber: game.currentRound + 1
            )
        }
    }
}

// MARK: - Score Card

private struct ScoreCard: View {
    let turn: Turn
    let displayName: String
    let isWinner: Bool
    let isFlipped: Bool

    var body: some View {
        ZStack {
            if isFlipped {
                frontFace
                    .rotation3DEffect(.degrees(0), axis: (x: 0, y: 1, z: 0))
            } else {
                backFace
                    .rotation3DEffect(.degrees(isFlipped ? 0 : 180), axis: (x: 0, y: 1, z: 0))
            }
        }
        .rotation3DEffect(.degrees(isFlipped ? 0 : 180), axis: (x: 0, y: 1, z: 0))
        .animation(.spring(response: 0.5, dampingFraction: 0.65), value: isFlipped)
    }

    private var frontFace: some View {
        VStack(spacing: 8) {
            Text(displayName)
                .font(.caption.bold())
                .foregroundColor(.white.opacity(0.7))

            if turn.qualified == true {
                Text("\(turn.finalScore ?? 0)")
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .foregroundColor(isWinner ? .yellow : .white)
            } else {
                Text("—")
                    .font(.system(size: 40, weight: .black))
                    .foregroundColor(.red.opacity(0.6))
                Text("no qualify")
                    .font(.caption2)
                    .foregroundColor(.red.opacity(0.5))
            }

            if isWinner {
                Label("Winner", systemImage: "crown.fill")
                    .font(.caption2.bold())
                    .foregroundColor(.yellow)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(isWinner ? Color.yellow.opacity(0.12) : Color.white.opacity(0.07))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(isWinner ? Color.yellow.opacity(0.4) : Color.clear, lineWidth: 1.5)
        )
    }

    private var backFace: some View {
        VStack {
            Image(systemName: "dice.fill")
                .font(.largeTitle)
                .foregroundColor(.white.opacity(0.2))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 130)
        .background(Color.white.opacity(0.05))
        .cornerRadius(16)
    }
}
