import SwiftUI
import Auth
import TwoFourTwentyFour

struct LobbyView: View {
    let game: Game

    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var gameService: GameService

    @State private var navigateToGame = false
    @State private var isStarting = false
    @State private var showShareSheet = false

    private var isHost: Bool {
        game.createdBy == auth.currentUser?.id
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 32) {
                roomCodeCard
                playerList
                Spacer()
                if isHost { startButton }
            }
            .padding()
        }
        .navigationTitle("Lobby")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark)
        .navigationDestination(isPresented: $navigateToGame) {
            GameView()
                .environmentObject(auth)
                .environmentObject(gameService)
        }
        .task {
            try? await gameService.loadPlayers(gameId: game.id)
        }
        .onChange(of: gameService.currentGame?.status) { _, status in
            if status == .active { navigateToGame = true }
        }
    }

    // MARK: - Subviews

    private var roomCodeCard: some View {
        VStack(spacing: 8) {
            Text("Room Code")
                .font(.caption)
                .foregroundColor(.white.opacity(0.4))
                .tracking(2)

            Text(game.roomCode)
                .font(.system(size: 64, weight: .black, design: .monospaced))
                .foregroundColor(.white)

            Button {
                showShareSheet = true
            } label: {
                Label("Share Code", systemImage: "square.and.arrow.up")
                    .font(.subheadline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.1))
                    .foregroundColor(.white)
                    .cornerRadius(20)
            }
        }
        .padding()
        .background(Color.white.opacity(0.05))
        .cornerRadius(20)
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(items: ["Join my 2-4-24 game! Room code: \(game.roomCode)"])
        }
    }

    private var playerList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(gameService.players.count) PLAYER\(gameService.players.count == 1 ? "" : "S")")
                .font(.caption2.bold())
                .foregroundColor(.white.opacity(0.4))
                .tracking(2)

            ForEach(gameService.players) { player in
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color.blue.opacity(0.3))
                        .frame(width: 36, height: 36)
                        .overlay(
                            Text(String(gameService.playerProfiles[player.playerId]?.displayName.prefix(1) ?? "?"))
                                .font(.headline)
                                .foregroundColor(.white)
                        )

                    Text(gameService.playerProfiles[player.playerId]?.displayName ?? "Player")
                        .foregroundColor(.white)

                    if player.playerId == game.createdBy {
                        Text("HOST")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.blue.opacity(0.3))
                            .foregroundColor(.blue)
                            .cornerRadius(6)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.05))
                .cornerRadius(12)
            }
        }
    }

    private var startButton: some View {
        Button {
            Task { await startGame() }
        } label: {
            HStack {
                if isStarting { ProgressView().tint(.white) }
                else { Label("Start Game", systemImage: "play.fill") }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(gameService.players.count >= 2 ? Color.blue : Color.gray)
            .foregroundColor(.white)
            .cornerRadius(16)
        }
        .disabled(gameService.players.count < 2 || isStarting)
    }

    private func startGame() async {
        isStarting = true
        defer { isStarting = false }
        try? await gameService.startGame(game.id)
    }
}

// MARK: - UIActivityViewController wrapper

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
