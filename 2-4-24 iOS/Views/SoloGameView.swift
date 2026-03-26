import SwiftUI
import TwoFourTwentyFour

// MARK: - Data

struct SoloRoundResult: Identifiable {
    let id = UUID()
    let roundNumber: Int
    let qualified: Bool
    let score: Int
}

// MARK: - Palette (shared across solo views)

private enum Solo {
    static let bgTop    = Color(red: 0.10, green: 0.06, blue: 0.03)
    static let bgBottom = Color(red: 0.20, green: 0.13, blue: 0.06)
    static let felt     = Color(red: 0.08, green: 0.24, blue: 0.13)
    static let feltEdge = Color(red: 0.14, green: 0.36, blue: 0.20)
    static let gold     = Color(red: 0.95, green: 0.78, blue: 0.25)
    static let panel    = Color(red: 0.14, green: 0.09, blue: 0.04)
}

// MARK: - Main View

/// Fully local solo experience — no Supabase calls.
/// Qualifying requires at least one kept 2 AND one kept 4.
/// Score = sum of all other kept dice (0 if unqualified).
struct SoloGameView: View {
    let totalRounds: Int

    @Environment(\.dismiss) private var dismiss

    @State private var roundNumber = 1
    @State private var dice: [Die] = Array(repeating: Die(), count: 6)
    @State private var rollCount = 0
    @State private var keptCountBeforeRoll = 0
    @State private var isRolling = false
    @State private var roundHistory: [SoloRoundResult] = []
    @State private var pendingResult: SoloRoundResult?
    @State private var showRoundSummary = false
    @State private var showFinalResults = false

    private let rollHaptic   = UIImpactFeedbackGenerator(style: .heavy)
    private let selectHaptic = UIImpactFeedbackGenerator(style: .medium)

    private var diceAvailableToRoll: Int { dice.filter { !$0.kept }.count }
    private var turnComplete: Bool { diceAvailableToRoll == 0 && rollCount > 0 }
    private var canRoll: Bool {
        !isRolling
        && diceAvailableToRoll > 0
        && (rollCount == 0 || currentKeptCount > keptCountBeforeRoll)
    }
    private var currentKeptCount: Int { dice.filter(\.kept).count }
    private var hasTwo: Bool { dice.contains(where: { $0.kept && $0.value == 2 }) }
    private var hasFour: Bool { dice.contains(where: { $0.kept && $0.value == 4 }) }
    private var isQualified: Bool { hasTwo && hasFour }

    /// Score = all kept dice minus exactly one 2 and one 4 (qualifiers).
    private var liveScore: Int {
        guard isQualified else { return 0 }
        var values = dice.filter(\.kept).map(\.value)
        if let i = values.firstIndex(of: 2) { values.remove(at: i) }
        if let i = values.firstIndex(of: 4) { values.remove(at: i) }
        return values.reduce(0, +)
    }
    private var runningTotal: Int { roundHistory.reduce(0) { $0 + $1.score } }
    private var qualifiedCount: Int { roundHistory.filter(\.qualified).count }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Solo.bgTop, Solo.bgBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                scoreHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 10)

                // Felt table
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Solo.felt)
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Solo.feltEdge, lineWidth: 1.5))
                        .shadow(color: .black.opacity(0.5), radius: 16, y: 6)

                    DiceSceneView(dice: dice, rollCount: rollCount) { index in
                        guard !isRolling, rollCount > 0 else { return }
                        toggleKeep(at: index)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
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
        .sheet(isPresented: $showRoundSummary) {
            if let result = pendingResult {
                SoloRoundSummarySheet(
                    result: result,
                    roundHistory: roundHistory,
                    totalRounds: totalRounds,
                    onNext: advanceRound,
                    onFinish: {
                        showRoundSummary = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            showFinalResults = true
                        }
                    }
                )
            }
        }
        .fullScreenCover(isPresented: $showFinalResults) {
            SoloResultsView(
                history: roundHistory,
                onPlayAgain: { showFinalResults = false; resetGame() },
                onHome: { dismiss() }
            )
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            Button("Quit") { dismiss() }
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.35))

            Spacer()

            // Round progress pips
            HStack(spacing: 6) {
                ForEach(0..<totalRounds, id: \.self) { i in
                    if i < roundHistory.count {
                        Circle()
                            .fill(roundHistory[i].qualified ? Color.green : Color.red.opacity(0.8))
                            .frame(width: 9, height: 9)
                    } else if i == roundNumber - 1 {
                        Circle()
                            .stroke(Solo.gold, lineWidth: 1.5)
                            .frame(width: 9, height: 9)
                    } else {
                        Circle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 9, height: 9)
                    }
                }
            }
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
                Text("TOTAL")
                    .font(.caption2.bold())
                    .foregroundColor(.white.opacity(0.35))
                    .tracking(1.5)
                Text("\(runningTotal)")
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .foregroundColor(Solo.gold)
                    .contentTransition(.numericText())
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
                    .foregroundColor(Solo.gold)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3), value: isQualified)
    }

    private func qualifierBadge(value: Int, met: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(met ? Solo.gold : Color.white.opacity(0.1))
                .frame(width: 34, height: 34)
                .shadow(color: met ? Solo.gold.opacity(0.6) : .clear, radius: 6)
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
                    Label("All dice kept — lock in your score", systemImage: "checkmark.circle.fill")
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
            Rectangle().fill(Solo.panel).frame(height: 1)

            Group {
                if turnComplete {
                    soloSubmitButton
                } else {
                    soloRollButton
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .background(Solo.panel.ignoresSafeArea(edges: .bottom))
        }
    }

    private var soloRollButton: some View {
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

    private var soloSubmitButton: some View {
        Button { bankRound() } label: {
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
                    Image(systemName: "checkmark.seal.fill")
                    Text("LOCK IN \(liveScore) PTS")
                        .font(.system(size: 18, weight: .black)).tracking(1)
                }
                .foregroundColor(.white)
                .padding(.vertical, 17)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 58)
        }
    }

    // MARK: - Actions

    private func toggleKeep(at index: Int) {
        guard dice[index].value > 0 else { return }
        selectHaptic.impactOccurred()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
            dice[index].kept.toggle()
        }
    }

    private func rollDice() {
        guard canRoll else { return }
        rollHaptic.impactOccurred(intensity: 0.9)
        keptCountBeforeRoll = currentKeptCount
        isRolling = true
        rollCount += 1
        let indices = dice.indices.filter { !dice[$0].kept }
        for i in indices { dice[i].value = Int.random(in: 1...6) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) { isRolling = false }
    }

    private func bankRound() {
        let result = SoloRoundResult(
            roundNumber: roundNumber,
            qualified: isQualified,
            score: liveScore   // liveScore already returns 0 when unqualified
        )
        pendingResult = result
        roundHistory.append(result)
        showRoundSummary = true
    }

    private func advanceRound() {
        roundNumber += 1
        resetDice()
        showRoundSummary = false
    }

    private func resetDice() {
        dice = Array(repeating: Die(), count: 6)
        rollCount = 0
        keptCountBeforeRoll = 0
        pendingResult = nil
    }

    private func resetGame() {
        roundNumber = 1
        roundHistory = []
        resetDice()
    }
}

// MARK: - Round Summary Sheet

private struct SoloRoundSummarySheet: View {
    let result: SoloRoundResult
    let roundHistory: [SoloRoundResult]
    let totalRounds: Int
    let onNext: () -> Void
    let onFinish: () -> Void

    private var isLastRound: Bool { roundHistory.count >= totalRounds }
    private var runningTotal: Int { roundHistory.reduce(0) { $0 + $1.score } }

    var body: some View {
        ZStack {
            Solo.bgTop.ignoresSafeArea()

            VStack(spacing: 28) {
                // Badge
                VStack(spacing: 10) {
                    Text(result.qualified ? "✅" : "❌")
                        .font(.system(size: 60))
                    Text(result.qualified ? "Qualified!" : "No qualifier")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Text(result.qualified ? "+\(result.score) points" : "0 points this round")
                        .font(.subheadline)
                        .foregroundColor(result.qualified ? .green : Color(red: 1, green: 0.4, blue: 0.4))
                }

                // Running total
                VStack(spacing: 4) {
                    Text("RUNNING TOTAL")
                        .font(.caption2.bold())
                        .foregroundColor(.white.opacity(0.3))
                        .tracking(2)
                    Text("\(runningTotal)")
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .foregroundColor(Solo.gold)
                }

                // Round pips
                HStack(spacing: 10) {
                    ForEach(roundHistory) { r in
                        VStack(spacing: 4) {
                            Circle()
                                .fill(r.qualified ? Color.green : Color.red.opacity(0.7))
                                .frame(width: 10, height: 10)
                            Text("\(r.score)")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.4))
                        }
                    }
                    ForEach(0..<max(0, totalRounds - roundHistory.count), id: \.self) { _ in
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            .frame(width: 10, height: 10)
                    }
                }

                // CTA
                Button {
                    if isLastRound { onFinish() } else { onNext() }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(red: 0.01, green: 0.38, blue: 0.15))
                            .offset(y: 4)
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(
                                colors: [Color(red: 0.18, green: 0.80, blue: 0.36),
                                         Color(red: 0.04, green: 0.62, blue: 0.24)],
                                startPoint: .top, endPoint: .bottom))
                        Text(isLastRound ? "See Final Results" : "Next Round →")
                            .font(.system(size: 18, weight: .black))
                            .tracking(0.5)
                            .foregroundColor(.white)
                            .padding(.vertical, 17)
                    }
                    .frame(height: 58)
                    .padding(.horizontal)
                }

                Spacer()
            }
            .padding(.top, 44)
            .padding(.horizontal)
        }
        .presentationDetents([.height(480)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Solo.bgTop)
    }
}

// MARK: - Final Results View

struct SoloResultsView: View {
    let history: [SoloRoundResult]
    let onPlayAgain: () -> Void
    let onHome: () -> Void

    private var totalScore: Int { history.reduce(0) { $0 + $1.score } }
    private var qualifiedCount: Int { history.filter(\.qualified).count }
    private var bestRound: SoloRoundResult? { history.max(by: { $0.score < $1.score }) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Solo.bgTop, Solo.bgBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Trophy section
                VStack(spacing: 8) {
                    Text("🎲")
                        .font(.system(size: 64))
                    Text("Game Over")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    Text(scoreComment)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                Spacer()

                // Stat cards
                HStack(spacing: 12) {
                    SoloStatCard(label: "Total\nScore", value: "\(totalScore)", color: Solo.gold)
                    SoloStatCard(label: "Rounds\nQualified", value: "\(qualifiedCount)/\(history.count)", color: Color.green.opacity(0.8))
                    if let best = bestRound {
                        SoloStatCard(label: "Best\nRound", value: "\(best.score)", color: Color(red: 0.6, green: 0.8, blue: 1.0))
                    }
                }
                .padding(.horizontal, 20)

                // Round breakdown
                VStack(spacing: 10) {
                    Text("ROUND BREAKDOWN")
                        .font(.caption2.bold())
                        .foregroundColor(.white.opacity(0.3))
                        .tracking(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ForEach(history) { r in
                        HStack {
                            Image(systemName: r.qualified ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(r.qualified ? .green : Color(red: 1, green: 0.4, blue: 0.4))
                            Text("Round \(r.roundNumber)")
                                .foregroundColor(.white)
                            Spacer()
                            Text(r.qualified ? "+\(r.score) pts" : "0 pts")
                                .font(.subheadline.bold())
                                .foregroundColor(r.qualified ? .white : .white.opacity(0.3))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(12)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)

                Spacer()

                // Actions
                VStack(spacing: 12) {
                    Button(action: onPlayAgain) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(red: 0.01, green: 0.38, blue: 0.15)).offset(y: 4)
                            RoundedRectangle(cornerRadius: 16)
                                .fill(LinearGradient(
                                    colors: [Color(red: 0.18, green: 0.80, blue: 0.36),
                                             Color(red: 0.04, green: 0.62, blue: 0.24)],
                                    startPoint: .top, endPoint: .bottom))
                            Label("Play Again", systemImage: "arrow.counterclockwise")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.vertical, 17)
                        }
                        .frame(height: 58)
                    }

                    Button(action: onHome) {
                        Text("Home")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 17)
                            .background(Color.white.opacity(0.08))
                            .foregroundColor(.white.opacity(0.7))
                            .cornerRadius(16)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
        }
    }

    private var scoreComment: String {
        let rate = history.isEmpty ? 0.0 : Double(qualifiedCount) / Double(history.count)
        switch rate {
        case 1.0:    return "Perfect session — qualified every round!"
        case 0.75...: return "Solid rolling. You've got the eye."
        case 0.5...:  return "Half your rounds qualified."
        default:     return "Keep chasing that 2 and 4."
        }
    }
}

// MARK: - Stat Card

private struct SoloStatCard: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(value)
                .font(.system(size: 28, weight: .black, design: .rounded))
                .foregroundColor(color)
            Text(label)
                .font(.caption2)
                .foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(Color.white.opacity(0.06))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.25), lineWidth: 1))
    }
}
