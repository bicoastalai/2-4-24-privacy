import Foundation

public enum GameStatus: String, Codable, Sendable {
    case waiting
    case active
    case complete
}

public struct Game: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let roomCode: String
    public let roundFormat: Int
    public var status: GameStatus
    public var currentRound: Int
    public let createdBy: UUID
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        roomCode: String,
        roundFormat: Int,
        status: GameStatus = .waiting,
        currentRound: Int = 1,
        createdBy: UUID,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.roomCode = roomCode
        self.roundFormat = roundFormat
        self.status = status
        self.currentRound = currentRound
        self.createdBy = createdBy
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case roomCode = "room_code"
        case roundFormat = "round_format"
        case status
        case currentRound = "current_round"
        case createdBy = "created_by"
        case createdAt = "created_at"
    }
}

public struct GameInsert: Encodable, Sendable {
    public let roomCode: String
    public let roundFormat: Int
    public let status: String
    public let currentRound: Int
    public let createdBy: UUID

    public init(roomCode: String, roundFormat: Int, createdBy: UUID) {
        self.roomCode = roomCode
        self.roundFormat = roundFormat
        self.status = GameStatus.waiting.rawValue
        self.currentRound = 1
        self.createdBy = createdBy
    }

    enum CodingKeys: String, CodingKey {
        case roomCode = "room_code"
        case roundFormat = "round_format"
        case status
        case currentRound = "current_round"
        case createdBy = "created_by"
    }
}
