import Foundation
@preconcurrency import Combine
import Auth
import Supabase
import TwoFourTwentyFour

/// Manages game lifecycle: creation, joining, round management, and realtime turn subscriptions.
///
/// Realtime: subscribes to `turns` filtered by `round_id`. When all players in a round
/// have `status = banked`, every subscribed client fires simultaneously for the reveal.
@MainActor
final class GameService: ObservableObject {
    static let shared = GameService()

    @Published var currentGame: Game?
    @Published var players: [GamePlayer] = []
    @Published var playerProfiles: [UUID: Profile] = [:]
    @Published var currentRound: Round?
    @Published var turns: [Turn] = []
    @Published var myTurn: Turn?
    @Published var isLoading = false
    @Published var error: String?

    private let client = SupabaseService.shared.client
    private var gameChannel: RealtimeChannelV2?
    private var turnsChannel: RealtimeChannelV2?
    // Subscription tokens must be retained — cancelling/deallocating removes the callback.
    private var gameSubscription: RealtimeSubscription?
    private var turnsSubscription: RealtimeSubscription?

    private init() {}

    // MARK: - Room Code

    private func generateRoomCode() -> String {
        String(format: "%04d", Int.random(in: 0...9999))
    }

    // MARK: - Create / Join

    /// Creates a new game and joins it as the host.
    func createGame(roundFormat: Int) async throws -> Game {
        guard let userId = AuthService.shared.currentUser?.id else {
            throw GameServiceError.notAuthenticated
        }
        let insert = GameInsert(
            roomCode: generateRoomCode(),
            roundFormat: roundFormat,
            createdBy: userId
        )
        let game: Game = try await client
            .from(Tables.games)
            .insert(insert)
            .select()
            .single()
            .execute()
            .value

        try await addPlayerToGame(gameId: game.id, playerId: userId)
        currentGame = game
        await subscribeToGame(game.id)
        return game
    }

    /// Joins a game by its 4-digit room code.
    func joinByCode(_ code: String) async throws -> Game {
        guard let userId = AuthService.shared.currentUser?.id else {
            throw GameServiceError.notAuthenticated
        }
        let game: Game = try await client
            .from(Tables.games)
            .select()
            .eq("room_code", value: code)
            .eq("status", value: GameStatus.waiting.rawValue)
            .single()
            .execute()
            .value

        try await addPlayerToGame(gameId: game.id, playerId: userId)
        currentGame = game
        await subscribeToGame(game.id)
        return game
    }

    private func addPlayerToGame(gameId: UUID, playerId: UUID) async throws {
        let insert = GamePlayerInsert(gameId: gameId, playerId: playerId)
        try await client
            .from(Tables.gamePlayers)
            .insert(insert)
            .execute()
    }

    // MARK: - Lobby

    func loadPlayers(gameId: UUID) async throws {
        let result: [GamePlayer] = try await client
            .from(Tables.gamePlayers)
            .select()
            .eq("game_id", value: gameId.uuidString)
            .execute()
            .value
        players = result
        await loadProfilesForPlayers(result.map(\.playerId))
    }

    private func loadProfilesForPlayers(_ ids: [UUID]) async {
        for id in ids {
            if playerProfiles[id] == nil {
                if let profile = try? await fetchProfile(id) {
                    playerProfiles[id] = profile
                }
            }
        }
    }

    private func fetchProfile(_ id: UUID) async throws -> Profile {
        try await client
            .from(Tables.profiles)
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    // MARK: - Game Start

    func startGame(_ gameId: UUID) async throws {
        try await client
            .from(Tables.games)
            .update(["status": GameStatus.active.rawValue])
            .eq("id", value: gameId.uuidString)
            .execute()

        try await startNewRound(gameId: gameId, roundNumber: 1)
    }

    // MARK: - Round Management

    func startNewRound(gameId: UUID, roundNumber: Int) async throws {
        let insert = RoundInsert(gameId: gameId, roundNumber: roundNumber)
        let round: Round = try await client
            .from(Tables.rounds)
            .insert(insert)
            .select()
            .single()
            .execute()
            .value

        currentRound = round

        guard let userId = AuthService.shared.currentUser?.id else { return }
        try await createTurn(roundId: round.id, playerId: userId)
        await subscribeToRound(round.id)
    }

    // MARK: - Turns

    private func createTurn(roundId: UUID, playerId: UUID) async throws {
        let insert = TurnInsert(roundId: roundId, playerId: playerId)
        let turn: Turn = try await client
            .from(Tables.turns)
            .insert(insert)
            .select()
            .single()
            .execute()
            .value
        myTurn = turn
    }

    func updateTurnDice(turnId: UUID, diceState: [Die], rollCount: Int) async throws {
        struct DiceUpdate: Encodable {
            let diceState: [Die]
            let rollCount: Int
            enum CodingKeys: String, CodingKey {
                case diceState = "dice_state"
                case rollCount = "roll_count"
            }
        }
        try await client
            .from(Tables.turns)
            .update(DiceUpdate(diceState: diceState, rollCount: rollCount))
            .eq("id", value: turnId.uuidString)
            .execute()
    }

    func bankTurn(turnId: UUID, diceState: [Die], finalScore: Int, qualified: Bool) async throws {
        let update = TurnBankUpdate(diceState: diceState, finalScore: finalScore, qualified: qualified)
        try await client
            .from(Tables.turns)
            .update(update)
            .eq("id", value: turnId.uuidString)
            .execute()
    }

    // MARK: - Round Results

    /// Called after all turns are banked. Awards a win to the highest qualifier score player.
    func resolveRound() async throws {
        guard let round = currentRound, let game = currentGame else { return }

        let qualifiedTurns = turns.filter { $0.qualified == true }
        let winner = qualifiedTurns.max(by: { ($0.finalScore ?? 0) < ($1.finalScore ?? 0) })

        if let winnerId = winner?.playerId {
            try await client
                .from(Tables.gamePlayers)
                .update(["round_wins": (players.first(where: { $0.playerId == winnerId })?.roundWins ?? 0) + 1])
                .eq("game_id", value: game.id.uuidString)
                .eq("player_id", value: winnerId.uuidString)
                .execute()
        }

        try await client
            .from(Tables.rounds)
            .update(["status": RoundStatus.complete.rawValue])
            .eq("id", value: round.id.uuidString)
            .execute()

        try await loadPlayers(gameId: game.id)
    }

    // MARK: - Realtime

    func subscribeToGame(_ gameId: UUID) async {
        // Unsubscribe previous game channel if re-entering a game
        await gameChannel?.unsubscribe()

        let channel = client.realtimeV2.channel("game-\(gameId)")

        // Register the callback before subscribing — required by the SDK
        gameSubscription = channel.onPostgresChange(
            UpdateAction.self,
            schema: "public",
            table: Tables.games,
            filter: "id=eq.\(gameId.uuidString)"
        ) { [weak self] update in
            guard let self else { return }
            if let game = try? update.decodeRecord(as: Game.self, decoder: JSONDecoder()) {
                Task { @MainActor [weak self] in self?.currentGame = game }
            }
        }

        try? await channel.subscribeWithError()
        gameChannel = channel
    }

    /// Subscribes to all turns in a round. When every player has banked, surfaces the result.
    func subscribeToRound(_ roundId: UUID) async {
        await turnsChannel?.unsubscribe()

        let channel = client.realtimeV2.channel("turns-\(roundId)")

        turnsSubscription = channel.onPostgresChange(
            AnyAction.self,
            schema: "public",
            table: Tables.turns,
            filter: "round_id=eq.\(roundId.uuidString)"
        ) { [weak self] _ in
            guard let self else { return }
            Task { [weak self] in await self?.refreshTurns(roundId: roundId) }
        }

        try? await channel.subscribeWithError()
        turnsChannel = channel
    }

    private func refreshTurns(roundId: UUID) async {
        do {
            let result: [Turn] = try await client
                .from(Tables.turns)
                .select()
                .eq("round_id", value: roundId.uuidString)
                .execute()
                .value
            turns = result

            if let myId = AuthService.shared.currentUser?.id {
                myTurn = result.first(where: { $0.playerId == myId })
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func unsubscribeAll() async {
        await gameChannel?.unsubscribe()
        await turnsChannel?.unsubscribe()
        gameChannel = nil
        turnsChannel = nil
        gameSubscription = nil
        turnsSubscription = nil
    }

    // MARK: - Rematch

    /// Resets all player wins, flips the game back to active round 1, and starts a fresh round.
    func rematch() async throws {
        guard let game = currentGame else { return }
        for player in players {
            try await client
                .from(Tables.gamePlayers)
                .update(["round_wins": 0])
                .eq("id", value: player.id.uuidString)
                .execute()
        }
        try await client
            .from(Tables.games)
            .update(["status": GameStatus.active.rawValue])
            .eq("id", value: game.id.uuidString)
            .execute()
        try await client
            .from(Tables.games)
            .update(["current_round": 1])
            .eq("id", value: game.id.uuidString)
            .execute()
        try await startNewRound(gameId: game.id, roundNumber: 1)
    }

    // MARK: - Helpers

    var allPlayersHaveBanked: Bool {
        guard !turns.isEmpty, !players.isEmpty else { return false }
        return turns.count == players.count && turns.allSatisfy { $0.status == .banked }
    }
}

enum GameServiceError: LocalizedError {
    case notAuthenticated
    case gameNotFound

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: return "Sign in to play."
        case .gameNotFound: return "No game found with that code."
        }
    }
}
