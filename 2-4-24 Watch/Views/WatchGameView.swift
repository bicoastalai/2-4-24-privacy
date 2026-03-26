import SwiftUI
import WatchKit
import TwoFourTwentyFour

struct WatchGameView: View {
    @EnvironmentObject private var connectivity: WatchConnectivityService

    @State private var dice: [Die] = Array(repeating: Die(), count: 6)
    @State private var keptBeforeRoll = 0
    @State private var rollCount = 0
    @State private var isBanked = false

    private var canRoll: Bool {
        !isBanked && rollCount < 3 && (rollCount == 0 || currentKeptCount > keptBeforeRoll)
    }

    private var currentKeptCount: Int { dice.filter(\.kept).count }

    var body: some View {
        VStack(spacing: 6) {
            statusBar

            WatchDiceView(dice: dice) { index in
                guard !isBanked else { return }
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                    dice[index].kept.toggle()
                }
            }

            rollInfo

            HStack(spacing: 6) {
                rollButton
                bankButton
            }
        }
        .padding(.horizontal, 4)
        .onAppear {
            dice = connectivity.myDice
            rollCount = connectivity.rollCount
            isBanked = connectivity.isBanked
        }
        .onChange(of: connectivity.myDice) { _, newDice in
            dice = newDice
        }
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        HStack {
            Text("Round \(connectivity.gameState?.roundNumber ?? 1)")
                .font(.caption2.bold())
                .foregroundColor(.white)
            Spacer()
            if let state = connectivity.gameState {
                Text("\(state.opponentsBanked)/\(state.totalPlayers - 1) banked")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.5))
            }
        }
    }

    // MARK: - Roll Info

    private var rollInfo: some View {
        HStack {
            Text("Roll \(rollCount)/3")
                .font(.caption2)
                .foregroundColor(.white.opacity(0.5))
            Spacer()
            if rollCount > 0 {
                Text("Score: \(computeScore())")
                    .font(.caption2.bold())
                    .foregroundColor(.white)
            }
        }
    }

    // MARK: - Buttons

    private var rollButton: some View {
        Button { rollDice() } label: {
            Image(systemName: "dice.fill")
                .font(.title3)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(canRoll ? .white : .gray)
        .disabled(!canRoll)
    }

    private var bankButton: some View {
        Button { bank() } label: {
            Image(systemName: "banknote.fill")
                .font(.title3)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.blue)
        .disabled(rollCount == 0 || isBanked)
    }

    // MARK: - Actions

    private func rollDice() {
        WKInterfaceDevice.current().play(.click)
        keptBeforeRoll = currentKeptCount
        rollCount += 1

        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
            for i in dice.indices where !dice[i].kept {
                dice[i].value = Int.random(in: 1...6)
            }
        }

        connectivity.sendRoll(dice: dice, rollCount: rollCount)
    }

    private func bank() {
        WKInterfaceDevice.current().play(.success)
        isBanked = true
        connectivity.sendBank(
            dice: dice,
            score: computeScore(),
            qualified: isQualified()
        )
    }

    private func computeScore() -> Int {
        dice.filter { $0.kept && !$0.isQualifier }.reduce(0) { $0 + $1.value }
    }

    private func isQualified() -> Bool {
        let kept = dice.filter(\.kept)
        return kept.contains(where: { $0.value == 2 }) && kept.contains(where: { $0.value == 4 })
    }
}
