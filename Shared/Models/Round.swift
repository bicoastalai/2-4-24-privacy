import Foundation

public enum RoundStatus: String, Codable, Sendable {
    case rolling
    case complete
}

public struct Round: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let gameId: UUID
    public let roundNumber: Int
    public var status: RoundStatus

    public init(id: UUID = UUID(), gameId: UUID, roundNumber: Int, status: RoundStatus = .rolling) {
        self.id = id
        self.gameId = gameId
        self.roundNumber = roundNumber
        self.status = status
    }

    enum CodingKeys: String, CodingKey {
        case id
        case gameId = "game_id"
        case roundNumber = "round_number"
        case status
    }
}

public struct RoundInsert: Encodable, Sendable {
    public let gameId: UUID
    public let roundNumber: Int
    public let status: String

    public init(gameId: UUID, roundNumber: Int) {
        self.gameId = gameId
        self.roundNumber = roundNumber
        self.status = RoundStatus.rolling.rawValue
    }

    enum CodingKeys: String, CodingKey {
        case gameId = "game_id"
        case roundNumber = "round_number"
        case status
    }
}
