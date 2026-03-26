import Foundation

public enum TurnStatus: String, Codable, Sendable {
    case rolling
    case banked
}

/// Represents a single physical die on the table.
public struct Die: Codable, Equatable, Sendable {
    public var value: Int
    public var kept: Bool

    public init(value: Int = 0, kept: Bool = false) {
        self.value = value
        self.kept = kept
    }

    /// A die is a qualifier when it shows 2 or 4 AND the player has chosen to keep it.
    public var isQualifier: Bool {
        kept && (value == 2 || value == 4)
    }
}

public struct Turn: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let roundId: UUID
    public let playerId: UUID
    public var diceState: [Die]
    public var rollCount: Int
    public var finalScore: Int?
    public var qualified: Bool?
    public var status: TurnStatus
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        roundId: UUID,
        playerId: UUID,
        diceState: [Die] = Array(repeating: Die(), count: 6),
        rollCount: Int = 0,
        finalScore: Int? = nil,
        qualified: Bool? = nil,
        status: TurnStatus = .rolling,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.roundId = roundId
        self.playerId = playerId
        self.diceState = diceState
        self.rollCount = rollCount
        self.finalScore = finalScore
        self.qualified = qualified
        self.status = status
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case roundId = "round_id"
        case playerId = "player_id"
        case diceState = "dice_state"
        case rollCount = "roll_count"
        case finalScore = "final_score"
        case qualified
        case status
        case createdAt = "created_at"
    }
}

public struct TurnInsert: Encodable, Sendable {
    public let roundId: UUID
    public let playerId: UUID
    public let diceState: [Die]
    public let rollCount: Int
    public let status: String

    public init(roundId: UUID, playerId: UUID) {
        self.roundId = roundId
        self.playerId = playerId
        self.diceState = Array(repeating: Die(), count: 6)
        self.rollCount = 0
        self.status = TurnStatus.rolling.rawValue
    }

    enum CodingKeys: String, CodingKey {
        case roundId = "round_id"
        case playerId = "player_id"
        case diceState = "dice_state"
        case rollCount = "roll_count"
        case status
    }
}

public struct TurnBankUpdate: Encodable, Sendable {
    public let diceState: [Die]
    public let finalScore: Int
    public let qualified: Bool
    public let status: String

    public init(diceState: [Die], finalScore: Int, qualified: Bool) {
        self.diceState = diceState
        self.finalScore = finalScore
        self.qualified = qualified
        self.status = TurnStatus.banked.rawValue
    }

    enum CodingKeys: String, CodingKey {
        case diceState = "dice_state"
        case finalScore = "final_score"
        case qualified
        case status
    }
}
