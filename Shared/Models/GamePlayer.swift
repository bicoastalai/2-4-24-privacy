import Foundation

public struct GamePlayer: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let gameId: UUID
    public let playerId: UUID
    public var roundWins: Int
    public let joinedAt: Date

    public init(id: UUID = UUID(), gameId: UUID, playerId: UUID, roundWins: Int = 0, joinedAt: Date = Date()) {
        self.id = id
        self.gameId = gameId
        self.playerId = playerId
        self.roundWins = roundWins
        self.joinedAt = joinedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case gameId = "game_id"
        case playerId = "player_id"
        case roundWins = "round_wins"
        case joinedAt = "joined_at"
    }
}

public struct GamePlayerInsert: Encodable, Sendable {
    public let gameId: UUID
    public let playerId: UUID

    public init(gameId: UUID, playerId: UUID) {
        self.gameId = gameId
        self.playerId = playerId
    }

    enum CodingKeys: String, CodingKey {
        case gameId = "game_id"
        case playerId = "player_id"
    }
}
