import Foundation

public enum SupabaseConfig {
    public static let projectURL = "https://fhmdfhfzylerwpqywvne.supabase.co"
    // TODO: Replace with your actual anon key from Supabase dashboard → Settings → API
    public static let anonKey = "sb_publishable_pQrRuBwaXInvJhQFQOlnUA_VEYxiO8T"
}

public enum GameConstants {
    public static let diceCount = 6
    public static let qualifiers: Set<Int> = [2, 4]
    public static let roomCodeLength = 4
}

public enum Tables {
    public static let profiles = "profiles"
    public static let games = "games"
    public static let gamePlayers = "game_players"
    public static let rounds = "rounds"
    public static let turns = "turns"
}
