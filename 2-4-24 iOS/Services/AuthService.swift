import Foundation
@preconcurrency import Combine
import Auth
import Supabase
import TwoFourTwentyFour

/// Manages phone OTP authentication and user profile lifecycle.
///
/// Flow:
/// 1. `sendOTP(phone:)` — Triggers Supabase to SMS a 6-digit code
/// 2. `verifyOTP(phone:code:)` — Exchanges code for a session
/// 3. `setDisplayName(_:)` — Upserts the profile row on first login
@MainActor
final class AuthService: ObservableObject {
    static let shared = AuthService()

    @Published var currentUser: User?
    @Published var currentProfile: Profile?
    @Published var isAuthenticated = false
    /// True when the user chose to skip sign-in. Solo play is fully available;
    /// multiplayer actions require signing in first.
    /// Defaults to true so the home screen shows immediately on first launch.
    @Published var isGuest = true
    @Published var isLoading = false
    @Published var authError: String?

    private let client = SupabaseService.shared.client

    private init() {
        Task { await restoreSession() }
    }

    // MARK: - Session

    private func restoreSession() async {
        do {
            let session = try await client.auth.session
            currentUser = session.user
            isAuthenticated = true
            await loadProfile(userId: session.user.id)
        } catch {
            isAuthenticated = false
        }
    }

    // MARK: - Phone OTP

    /// Sends a 6-digit OTP via SMS to the given phone number.
    func sendOTP(phone: String) async throws {
        isLoading = true
        defer { isLoading = false }
        authError = nil
        do {
            try await client.auth.signInWithOTP(phone: phone)
        } catch {
            authError = error.localizedDescription
            throw error
        }
    }

    /// Verifies the OTP code and establishes a session. Loads the user's profile if one exists.
    func verifyOTP(phone: String, code: String) async throws {
        isLoading = true
        defer { isLoading = false }
        authError = nil
        do {
            let session = try await client.auth.verifyOTP(
                phone: phone,
                token: code,
                type: .sms
            )
            currentUser = session.user
            isAuthenticated = true
            await loadProfile(userId: session.user.id)
        } catch {
            authError = error.localizedDescription
            throw error
        }
    }

    // MARK: - Profile

    /// Creates or updates the display name for the current user.
    func setDisplayName(_ name: String) async throws {
        guard let user = currentUser else { throw AppAuthError.notAuthenticated }
        let insert = ProfileInsert(
            id: user.id,
            phone: user.phone ?? "",
            displayName: name
        )
        let saved: Profile = try await client
            .from(Tables.profiles)
            .upsert(insert)
            .select()
            .single()
            .execute()
            .value
        currentProfile = saved
    }

    // MARK: - Guest

    /// Skips authentication entirely. Solo play works; multiplayer prompts sign-in.
    func continueAsGuest() {
        isGuest = true
        currentProfile = Profile(
            id: UUID(),
            phone: "",
            displayName: "Guest",
            createdAt: Date()
        )
    }

    // MARK: - Sign Out

    func signOut() async throws {
        if isAuthenticated {
            try await client.auth.signOut()
        }
        currentUser = nil
        currentProfile = nil
        isAuthenticated = false
        isGuest = false
    }

    // MARK: - Private

    private func loadProfile(userId: UUID) async {
        do {
            let profile: Profile = try await client
                .from(Tables.profiles)
                .select()
                .eq("id", value: userId.uuidString)
                .single()
                .execute()
                .value
            currentProfile = profile
        } catch {
            // Profile row not yet created — user will be prompted for display name
            currentProfile = nil
        }
    }
}

enum AppAuthError: LocalizedError {
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: return "You must be signed in to do that."
        }
    }
}
