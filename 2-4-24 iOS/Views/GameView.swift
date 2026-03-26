import SwiftUI
import Auth
import TwoFourTwentyFour

struct GameView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var gameService: GameService

    @State private var dice: [Die] = Array(repeating: Die(), count: 6)
    @State private var isRolling = false
    @State private var isSubmitting = false
    @State private var keptCountBeforeRoll = 0
    @State private var rollCount = 0
    @State private var navigateToReveal = false

    private let rollHaptic   = UIImpactFeedbackGenerator(style: .heavy)
    private let selectHaptic = UIImpactFeedbackGenerator(style: .medium)

    private var myTurn: Turn? { gameService.myTurn }

    /// Dice still available to roll (not yet kept).
    private var diceAvailableToRoll: Int { dice.filter { !$0.kept }.count }

    /// All dice have been assigned — the turn is complete.
    private var turnComplete: Bool { diceAvailableToRoll == 0 && rollCount > 0 }

    private var canRoll: Bool {
        !isRolling && !isSubmitting
        && diceAvailableToRoll > 0
        && (rollCount == 0 || currentKeptCount > keptCountBeforeRoll)
    }
    private var currentKeptCount: Int { dice.filter(\.kept).count }

    // Qualification state
    private var hasTwo:      Bool { dice.contains(where: { $0.kept && $0.value == 2 }) }
    private var hasFour:     Bool { dice.contains(where: { $0.kept && $0.value == 4 }) }
    private var isQualified: Bool { hasTwo && hasFour }

    // Palette
    private let bgTop    = Color(red: 0.10, green: 0.06, blue: 0.03)
    private let bgBottom = Color(red: 0.20, green: 0.13, blue: 0.06)
    private let felt     = Color(red: 0.08, green: 0.24, blue: 0.13)
    private let feltEdge = Color(red: 0.14, green: 0.36, blue: 0.20)
    private let gold     = Color(red: 0.95, green: 0.78, blue: 0.25)

    var body: some View {
        ZStack {
            LinearGradient(colors: [bgTop, bgBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                opponentBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                scoreHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                // Felt table
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(felt)
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(feltEdge, lineWidth: 1.5))
                        .shadow(color: .black.opacity(0.5), radius: 16, y: 6)

                    DiceSceneView(dice: dice, rollCount: rollCount) { index in
                        guard !isRolling, rollCount > 0 else { return }
                        toggleKeep(at: index)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .frame(height: 380)

                qualifierIndicator
                    .padding(.horizontal, 20)
                    .padding(.top, 14)

                rollInfo
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                Spacer(minLength: 0)

                bottomPanel
            }
        }
        .navigationTitle("Round \(gameService.currentGame?.currentRound ?? 1)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark)
        .navigationBarBackButtonHidden()
        .navigationDestination(isPresented: $navigateToReveal) {
            RevealView()
                .environmentObject(auth)
                .environmentObject(gameService)
        }
        .onChange(of: gameService.allPlayersHaveBanked) { _, allBanked in
            if allBanked { navigateToReveal = true }
        }
        .task {
            if let turn = myTurn { dice = turn.diceState }
        }
    }

    // MARK: - Opponent Bar

    private var opponentBar: some View {
        HStack(spacing: 8) {
            ForEach(gameService.turns.filter { $0.playerId != auth.currentUser?.id }) { turn in
                let banked = turn.status == .banked
                HStack(spacing: 6) {
                    Circle()
                        .fill(banked ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                        .shadow(color: banked ? .green.opacity(0.8) : .orange.opacity(0.8), radius: 4)
                    Text(gameService.playerProfiles[turn.playerId]?.displayName ?? "Opp")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.85))
                    Text(banked ? "done" : "rolling…")
                        .font(.caption2)
                        .foregroundColor(banked ? .green : .orange)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.08))
                .cornerRadius(20)
            }
            Spacer()
        }
    }

    // MARK: - Score Header

    private var scoreHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("YOUR SCORE")
                    .font(.caption2.bold())
                    .foregroundColor(.white.opacity(0.35))
                    .tracking(1.5)
                Text("\(liveScore)")
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .foregroundColor(rollCount > 0 ? .white : .white.opacity(0.3))
                    .contentTransition(.numericText())
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("ROUND")
                    .font(.caption2.bold())
                    .foregroundColor(.white.opacity(0.35))
                    .tracking(1.5)
                Text("\(gameService.currentGame?.currentRound ?? 1)")
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .foregroundColor(gold)
            }
        }
    }

    // MARK: - Qualifier Indicator

    private var qualifierIndicator: some View {
        HStack(spacing: 12) {
            Text("QUALIFIERS")
                .font(.caption2.bold())
                .foregroundColor(.white.opacity(0.3))
                .tracking(1.5)
            Spacer()
            HStack(spacing: 8) {
                qualifierBadge(value: 2, met: hasTwo)
                qualifierBadge(value: 4, met: hasFour)
            }
            if isQualified {
                Label("Qualified!", systemImage: "checkmark.seal.fill")
                    .font(.caption.bold())
                    .foregroundColor(gold)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3), value: isQualified)
    }

    private func qualifierBadge(value: Int, met: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(met ? gold : Color.white.opacity(0.1))
                .frame(width: 34, height: 34)
                .shadow(color: met ? gold.opacity(0.6) : .clear, radius: 6)
            Image(systemName: met ? "checkmark" : "\(value).circle")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(met ? .black : .white.opacity(0.4))
        }
        .animation(.spring(response: 0.25), value: met)
    }

    // MARK: - Roll Info

    private var rollInfo: some View {
        HStack {
            HStack(spacing: 6) {
                if rollCount == 0 {
                    Text("Roll all six dice to begin")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.3))
                } else if turnComplete {
                    Label("All dice kept — submit your score", systemImage: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundColor(.green.opacity(0.8))
                } else {
                    Text("Roll \(rollCount)")
                        .font(.caption2.bold())
                        .foregroundColor(.white.opacity(0.5))
                    Text("·")
                        .foregroundColor(.white.opacity(0.2))
                    Text("\(diceAvailableToRoll) dice left")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.3))
                }
            }
            Spacer()
            if rollCount > 0 && !turnComplete && currentKeptCount <= keptCountBeforeRoll {
                Label("Keep ≥1 die first", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundColor(.orange)
            }
        }
    }

    // MARK: - Bottom Panel

    private var bottomPanel: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(red: 0.14, green: 0.09, blue: 0.04)).frame(height: 1)

            Group {
                if turnComplete {
                    submitButton
                } else {
                    rollButton
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .background(
                Color(red: 0.14, green: 0.09, blue: 0.04)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
    }

    private var rollButton: some View {
        Button { rollDice() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(canRoll
                          ? Color(red: 0.01, green: 0.38, blue: 0.15)
                          : Color(red: 0.15, green: 0.15, blue: 0.15))
                    .offset(y: 4)
                RoundedRectangle(cornerRadius: 16)
                    .fill(canRoll
                          ? LinearGradient(
                                colors: [Color(red: 0.18, green: 0.80, blue: 0.36),
                                         Color(red: 0.04, green: 0.62, blue: 0.24)],
                                startPoint: .top, endPoint: .bottom)
                          : LinearGradient(
                                colors: [Color.white.opacity(0.12), Color.white.opacity(0.07)],
                                startPoint: .top, endPoint: .bottom))
                HStack(spacing: 8) {
                    if isRolling { ProgressView().tint(.white).scaleEffect(0.85) }
                    else {
                        Image(systemName: "dice.fill")
                        Text(rollCount == 0 ? "ROLL ALL" : "ROLL AGAIN")
                            .font(.system(size: 18, weight: .black)).tracking(1)
                    }
                }
                .foregroundColor(canRoll ? .white : .white.opacity(0.3))
                .padding(.vertical, 17)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 58)
        }
        .disabled(!canRoll)
    }

    private var submitButton: some View {
        Button { submitTurn() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(red: 0.60, green: 0.28, blue: 0.00))
                    .offset(y: 4)
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(
                        colors: [Color(red: 1.0, green: 0.60, blue: 0.08),
                                 Color(red: 0.9, green: 0.43, blue: 0.00)],
                        startPoint: .top, endPoint: .bottom))
                HStack(spacing: 8) {
                    if isSubmitting { ProgressView().tint(.white).scaleEffect(0.85) }
                    else {
                        Image(systemName: "checkmark.seal.fill")
                        Text("LOCK IN \(liveScore) PTS")
                            .font(.system(size: 18, weight: .black)).tracking(1)
                    }
                }
                .foregroundColor(.white)
                .padding(.vertical, 17)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 58)
        }
        .disabled(isSubmitting)
    }

    // MARK: - Actions

    private func rollDice() {
        guard canRoll else { return }
        rollHaptic.impactOccurred(intensity: 0.9)
        keptCountBeforeRoll = currentKeptCount
        isRolling = true
        rollCount += 1

        let indices = dice.indices.filter { !dice[$0].kept }
        for i in indices { dice[i].value = Int.random(in: 1...6) }

        // 0.90s matches animation: 0.55 tumble + 0.24/0.31 arc + 0.06/0.18 bounce
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) {
            isRolling = false
            Task { try? await syncDice() }
        }
    }

    private func toggleKeep(at index: Int) {
        guard dice[index].value > 0 else { return }
        selectHaptic.impactOccurred()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
            dice[index].kept.toggle()
        }
        Task { try? await syncDice() }
    }

    private func submitTurn() {
        guard let turn = myTurn else { return }
        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            try? await gameService.bankTurn(
                turnId: turn.id,
                diceState: dice,
                finalScore: computeScore(),
                qualified: isQualified
            )
        }
    }

    private func syncDice() async throws {
        guard let turn = myTurn else { return }
        try await gameService.updateTurnDice(turnId: turn.id, diceState: dice, rollCount: rollCount)
    }

    // MARK: - Scoring

    /// Live score shown while rolling (updates as dice are kept).
    private var liveScore: Int { computeScore() }

    /// Score = sum of all kept dice minus exactly one qualifying 2 and one qualifying 4.
    /// Extra 2s or 4s count as normal scoring dice.
    /// Returns 0 if the player hasn't secured both a 2 and a 4.
    private func computeScore() -> Int {
        guard isQualified else { return 0 }
        var values = dice.filter(\.kept).map(\.value)
        if let i = values.firstIndex(of: 2) { values.remove(at: i) }
        if let i = values.firstIndex(of: 4) { values.remove(at: i) }
        return values.reduce(0, +)
    }
}
