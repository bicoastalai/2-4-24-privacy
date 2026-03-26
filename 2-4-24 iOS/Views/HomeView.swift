import SwiftUI
import Auth
import TwoFourTwentyFour

// MARK: - Identifiable wrapper for Int (solo session launch)

private struct SoloSession: Identifiable {
    let id = UUID()
    let totalRounds: Int
}

// MARK: - Home View

struct HomeView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var game: GameService

    @State private var showCreateSheet = false
    @State private var showJoinSheet = false
    @State private var showSoloSetup = false
    @State private var showSignInPrompt = false
    @State private var soloSession: SoloSession? = nil
    @State private var joinCode = ""
    @State private var isJoining = false
    @State private var joinError: String? = nil
    @State private var navigateToLobby = false

    // Palette — matches GameView/SoloGameView
    private let bgTop    = Color(red: 0.10, green: 0.06, blue: 0.03)
    private let bgBottom = Color(red: 0.20, green: 0.13, blue: 0.06)
    private let panel    = Color(red: 0.06, green: 0.04, blue: 0.02)
    private let gold     = Color(red: 0.95, green: 0.78, blue: 0.25)

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                // ── Background ────────────────────────────────────────
                LinearGradient(colors: [bgTop, bgBottom], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                diceTexture

                // Central gold glow
                RadialGradient(
                    colors: [gold.opacity(0.07), .clear],
                    center: UnitPoint(x: 0.5, y: 0.38),
                    startRadius: 0,
                    endRadius: 280
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                // ── Content ───────────────────────────────────────────
                VStack(spacing: 0) {
                    titleSection
                        .padding(.top, 72)

                    Spacer()

                    menuPanel
                }
                .ignoresSafeArea(edges: .bottom)
            }
            .navigationBarHidden(true)
            .navigationDestination(isPresented: $navigateToLobby) {
                if let g = game.currentGame {
                    LobbyView(game: g)
                        .environmentObject(auth)
                        .environmentObject(game)
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                CreateGameSheet { format in
                    Task { await createGame(format: format) }
                }
            }
            .sheet(isPresented: $showJoinSheet) { joinSheet }
            .sheet(isPresented: $showSoloSetup) {
                SoloSetupSheet { rounds in
                    soloSession = SoloSession(totalRounds: rounds)
                }
            }
            .fullScreenCover(item: $soloSession) { session in
                SoloGameView(totalRounds: session.totalRounds)
            }
            .sheet(isPresented: $showSignInPrompt) {
                signInPromptSheet
            }
        }
    }

    // MARK: - Background Dice Texture

    /// Scattered translucent Unicode die faces — gives a casino-table felt texture feel.
    private var diceTexture: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(diceDecorations, id: \.0) { item in
                    Text(item.symbol)
                        .font(.system(size: item.size))
                        .foregroundColor(.white)
                        .opacity(item.opacity)
                        .rotationEffect(.degrees(item.rotation))
                        .position(
                            x: geo.size.width  * item.x,
                            y: geo.size.height * item.y
                        )
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private let diceDecorations: [(symbol: String, x: CGFloat, y: CGFloat, size: CGFloat, rotation: Double, opacity: Double, _: Int)] = [
        ("⚀", 0.08, 0.08, 56, -18,  0.06, 0),
        ("⚄", 0.88, 0.07, 68,  22,  0.05, 1),
        ("⚂", 0.04, 0.38, 40, -32,  0.05, 2),
        ("⚅", 0.92, 0.32, 80,   8,  0.04, 3),
        ("⚁", 0.12, 0.68, 48,  28,  0.05, 4),
        ("⚃", 0.84, 0.62, 60, -14,  0.04, 5),
        ("⚄", 0.50, 0.12, 44,  40,  0.04, 6),
        ("⚂", 0.62, 0.78, 72, -22,  0.04, 7),
        ("⚀", 0.35, 0.88, 36,  15,  0.04, 8),
        ("⚅", 0.22, 0.22, 32, -10,  0.03, 9),
    ]

    // MARK: - Title Section

    private var titleSection: some View {
        VStack(spacing: 10) {
            // Decorative top rule
            HStack(spacing: 10) {
                Rectangle().fill(gold.opacity(0.4)).frame(height: 1)
                Image(systemName: "die.face.5.fill")
                    .font(.caption)
                    .foregroundColor(gold.opacity(0.6))
                Rectangle().fill(gold.opacity(0.4)).frame(height: 1)
            }
            .padding(.horizontal, 48)

            // Game title
            Text("2-4-24")
                .font(.system(size: 80, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [gold, Color.white, gold],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: gold.opacity(0.5), radius: 24, y: 4)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 3)

            // Tagline
            Text("DICE  ·  QUALIFY  ·  BANK")
                .font(.system(size: 11, weight: .semibold))
                .tracking(4)
                .foregroundColor(.white.opacity(0.35))

            // Bottom rule
            HStack(spacing: 10) {
                Rectangle().fill(gold.opacity(0.4)).frame(height: 1)
                Image(systemName: "die.face.2.fill")
                    .font(.caption)
                    .foregroundColor(gold.opacity(0.6))
                Rectangle().fill(gold.opacity(0.4)).frame(height: 1)
            }
            .padding(.horizontal, 48)

            // Player welcome
            if let name = auth.currentProfile?.displayName {
                Text("Welcome back, \(name)")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.top, 6)
            }
        }
    }

    // MARK: - Menu Panel

    private var menuPanel: some View {
        VStack(spacing: 0) {
            // Drag handle
            Capsule()
                .fill(Color.white.opacity(0.18))
                .frame(width: 36, height: 4)
                .padding(.top, 14)
                .padding(.bottom, 8)

            // Menu rows
            menuRow(
                icon: "die.face.5.fill",
                iconColor: gold,
                title: "SOLO PLAY",
                subtitle: "Practice your rolls, no waiting",
                action: { showSoloSetup = true }
            )

            menuDivider

            menuRow(
                icon: "plus.circle.fill",
                iconColor: auth.isGuest ? Color.white.opacity(0.2) : Color(red: 0.2, green: 0.65, blue: 1.0),
                title: "NEW GAME",
                subtitle: auth.isGuest ? "Sign in to play with friends" : "Create a room and invite friends",
                locked: auth.isGuest,
                action: { auth.isGuest ? (showSignInPrompt = true) : (showCreateSheet = true) }
            )

            menuDivider

            menuRow(
                icon: "number.circle.fill",
                iconColor: auth.isGuest ? Color.white.opacity(0.2) : Color.white.opacity(0.5),
                title: "JOIN GAME",
                subtitle: auth.isGuest ? "Sign in to join a room" : "Enter a 4-digit room code",
                locked: auth.isGuest,
                action: { auth.isGuest ? (showSignInPrompt = true) : (showJoinSheet = true) }
            )

            // Sign in / sign out
            Button {
                if auth.isGuest {
                    auth.isGuest = false   // drop back to AuthView
                } else {
                    Task { try? await auth.signOut() }
                }
            } label: {
                Text(auth.isGuest ? "Sign in for multiplayer →" : "Sign out")
                    .font(.footnote)
                    .foregroundColor(auth.isGuest ? Color(red: 0.95, green: 0.78, blue: 0.25).opacity(0.6) : .white.opacity(0.18))
            }
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity)
        .background(
            panel
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 32,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 32,
                        style: .continuous
                    )
                )
        )
        .overlay(alignment: .top) {
            // Gold top border on the panel
            UnevenRoundedRectangle(
                topLeadingRadius: 32,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 32,
                style: .continuous
            )
            .stroke(gold.opacity(0.25), lineWidth: 1)
        }
    }

    private func menuRow(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        locked: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 20) {
                Image(systemName: icon)
                    .font(.system(size: 30))
                    .foregroundColor(iconColor)
                    .frame(width: 38)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 20, weight: .black))
                        .tracking(0.5)
                        .foregroundColor(locked ? .white.opacity(0.3) : .white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.3))
                }

                Spacer()

                Image(systemName: locked ? "lock.fill" : "chevron.right")
                    .font(.system(size: locked ? 14 : 13, weight: .semibold))
                    .foregroundColor(locked ? gold.opacity(0.4) : .white.opacity(0.15))
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowButtonStyle())
        .opacity(locked ? 0.7 : 1.0)
    }

    // MARK: - Sign-in Prompt Sheet

    private var signInPromptSheet: some View {
        ZStack {
            Color(red: 0.06, green: 0.04, blue: 0.02).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 44))
                    .foregroundColor(gold)

                VStack(spacing: 6) {
                    Text("Sign in for Multiplayer")
                        .font(.title3.bold())
                        .foregroundColor(.white)
                    Text("Create and join games with friends\nusing your phone number.")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.4))
                        .multilineTextAlignment(.center)
                }

                Button {
                    showSignInPrompt = false
                    auth.isGuest = false
                } label: {
                    Text("Sign In")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(gold)
                        .foregroundColor(.black)
                        .cornerRadius(14)
                }

                Button("Maybe later") { showSignInPrompt = false }
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.3))

                Spacer()
            }
            .padding(32)
        }
        .presentationDetents([.height(360)])
        .presentationBackground(Color(red: 0.06, green: 0.04, blue: 0.02))
    }

    private var menuDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
            .padding(.leading, 80)
    }

    // MARK: - Join Sheet

    private var joinSheet: some View {
        ZStack {
            Color(red: 0.06, green: 0.04, blue: 0.02).ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Join a Game")
                    .font(.title3.bold())
                    .foregroundColor(.white)

                TextField("Room code", text: $joinCode)
                    .keyboardType(.numberPad)
                    .font(.system(size: 44, weight: .black, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(Color.white.opacity(0.07))
                    .foregroundColor(.white)
                    .tint(.white)
                    .cornerRadius(14)

                if let err = joinError {
                    Text(err).font(.caption).foregroundColor(.red)
                }

                Button {
                    Task { await joinGame() }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(red: 0.01, green: 0.38, blue: 0.15)).offset(y: 4)
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(
                                colors: [Color(red: 0.18, green: 0.80, blue: 0.36),
                                         Color(red: 0.04, green: 0.62, blue: 0.24)],
                                startPoint: .top, endPoint: .bottom))
                        HStack {
                            if isJoining { ProgressView().tint(.white) }
                            else { Label("Join", systemImage: "arrow.right.circle.fill") }
                        }
                        .foregroundColor(.white)
                        .padding(.vertical, 16)
                    }
                    .frame(height: 54)
                }
                .disabled(joinCode.count != 4 || isJoining)

                Spacer()
            }
            .padding(32)
        }
        .presentationDetents([.height(340)])
        .presentationBackground(Color(red: 0.06, green: 0.04, blue: 0.02))
    }

    // MARK: - Actions

    private func createGame(format: Int) async {
        do {
            _ = try await game.createGame(roundFormat: format)
            showCreateSheet = false
            navigateToLobby = true
        } catch { }
    }

    private func joinGame() async {
        isJoining = true
        defer { isJoining = false }
        do {
            _ = try await game.joinByCode(joinCode)
            showJoinSheet = false
            navigateToLobby = true
            joinError = nil
        } catch {
            joinError = error.localizedDescription
        }
    }
}

// MARK: - Menu Row Button Style

/// Subtle press-down highlight on tap — no full button frame flash.
private struct MenuRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.white.opacity(0.06) : Color.clear)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Create Game Sheet

private struct CreateGameSheet: View {
    let onCreate: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.04, blue: 0.02).ignoresSafeArea()

            VStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text("New Game")
                        .font(.title3.bold())
                        .foregroundColor(.white)
                    Text("Best of…")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.35))
                }

                ForEach([1, 3, 5], id: \.self) { format in
                    Button {
                        onCreate(format)
                        dismiss()
                    } label: {
                        Text(format == 1 ? "1 Round" : "Best of \(format)")
                            .font(.system(size: 20, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(Color.white.opacity(0.07))
                            .foregroundColor(.white)
                            .cornerRadius(14)
                    }
                }
                Spacer()
            }
            .padding(32)
        }
        .presentationDetents([.height(320)])
        .presentationBackground(Color(red: 0.06, green: 0.04, blue: 0.02))
    }
}

// MARK: - Solo Setup Sheet

private struct SoloSetupSheet: View {
    let onStart: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.04, blue: 0.02).ignoresSafeArea()
            VStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text("Solo Play")
                        .font(.title3.bold())
                        .foregroundColor(.white)
                    Text("How many rounds?")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.35))
                }

                ForEach([1, 3, 5], id: \.self) { rounds in
                    Button {
                        onStart(rounds)
                        dismiss()
                    } label: {
                        Text("\(rounds) \(rounds == 1 ? "round" : "rounds")")
                            .font(.system(size: 20, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(Color.white.opacity(0.07))
                            .foregroundColor(.white)
                            .cornerRadius(14)
                    }
                }
                Spacer()
            }
            .padding(32)
        }
        .presentationDetents([.height(320)])
        .presentationBackground(Color(red: 0.06, green: 0.04, blue: 0.02))
    }
}
