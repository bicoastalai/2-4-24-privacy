import Foundation

public struct Profile: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let phone: String
    public var displayName: String
    public let createdAt: Date

    public init(id: UUID, phone: String, displayName: String, createdAt: Date = Date()) {
        self.id = id
        self.phone = phone
        self.displayName = displayName
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case phone
        case displayName = "display_name"
        case createdAt = "created_at"
    }
}

public struct ProfileInsert: Encodable, Sendable {
    public let id: UUID
    public let phone: String
    public let displayName: String

    public init(id: UUID, phone: String, displayName: String) {
        self.id = id
        self.phone = phone
        self.displayName = displayName
    }

    enum CodingKeys: String, CodingKey {
        case id
        case phone
        case displayName = "display_name"
    }
}
