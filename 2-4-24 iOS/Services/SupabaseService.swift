import Foundation
import Supabase
import TwoFourTwentyFour

/// Singleton wrapper around the Supabase client.
/// All other services access Supabase through this shared instance.
final class SupabaseService: @unchecked Sendable {
    static let shared = SupabaseService()

    let client: SupabaseClient

    private init() {
        // emitLocalSessionAsInitialSession opts into the upcoming v3 default:
        // the locally stored session is emitted immediately without waiting for
        // a refresh attempt. AuthService checks session.isExpired before trusting it.
        client = SupabaseClient(
            supabaseURL: URL(string: SupabaseConfig.projectURL)!,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(
                auth: .init(emitLocalSessionAsInitialSession: true)
            )
        )
    }
}
