import SwiftUI
import Auth
import TwoFourTwentyFour

struct LeaderboardView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var gameService: GameService

    @State private var isRematching = false

    private var target: Int {
        ((gameService.currentGame?.roundFormat ?? 1) + 1) / 2
    }

    private var matchWinner: GamePlayer? {
        gameService.players.first(where: { $0.roundWins >= target })
    }

    private var sortedPlayers: [GamePlayer] {
        gameService.players.sorted { $0.roundWins > $1.roundWins }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 32) {
                if let winner = matchWinner {
                    winnerBanner(for: winner)
                }

                podium

                rematchButton
                    .padding(.horizontal)

                Spacer()
            }
            .padding()
        }
        .navigationTitle("Match Over")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark)
        .navigationBarBackButtonHidden()
    }

    // MARK: - Winner Banner

    private func winnerBanner(for player: GamePlayer) -> some View {
        VStack(spacing: 8) {
            Text("🏆")
                .font(.system(size: 60))
            Text(gameService.playerProfiles[player.playerId]?.displayName ?? "Player")
                .font(.title.bold())
                .foregroundColor(.white)
            Text("wins the match!")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.5))
        }
    }

    // MARK: - Podium

    private var podium: some View {
        VStack(spacing: 12) {
            Text("FINAL SCORE")
                .font(.caption2.bold())
                .foregroundColor(.white.opacity(0.3))
                .tracking(2)

            ForEach(Array(sortedPlayers.enumerated()), id: \.element.id) { rank, player in
                HStack(spacing: 14) {
                    Text("\(rank + 1)")
                        .font(.headline)
                        .foregroundColor(rank == 0 ? .yellow : .white.opacity(0.4))
                        .frame(width: 24)

                    Text(gameService.playerProfiles[player.playerId]?.displayName ?? "Player")
                        .font(.headline)
                        .foregroundColor(.white)

                    Spacer()

                    PipRow(wins: player.roundWins, target: target)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(rank == 0 ? Color.yellow.opacity(0.1) : Color.white.opacity(0.05))
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(rank == 0 ? Color.yellow.opacity(0.3) : Color.clear, lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Rematch

    private var isHost: Bool {
        guard let game = gameService.currentGame,
              let userId = auth.currentUser?.id else { return false }
        return game.createdBy == userId
    }

    private var rematchButton: some View {
        Button {
            Task { await rematch() }
        } label: {
            HStack {
                if isRematching { ProgressView().tint(.white) }
                else { Label("Rematch", systemImage: "arrow.counterclockwise") }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.white.opacity(0.1))
            .foregroundColor(.white)
            .cornerRadius(14)
        }
        .disabled(isRematching || !isHost)
    }

    private func rematch() async {
        isRematching = true
        defer { isRematching = false }
        try? await gameService.rematch()
    }
}

// MARK: - Pip Row

private struct PipRow: View {
    let wins: Int
    let target: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<target, id: \.self) { i in
                Circle()
                    .fill(i < wins ? Color.blue : Color.white.opacity(0.15))
                    .frame(width: 12, height: 12)
            }
        }
    }
}
