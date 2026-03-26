import SwiftUI
import TwoFourTwentyFour

/// Lightweight 2D dice renderer for watchOS. No SceneKit — pure SwiftUI shapes.
struct WatchDiceView: View {
    let dice: [Die]
    let onDieTapped: (Int) -> Void

    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(dice.enumerated()), id: \.offset) { i, die in
                SingleWatchDie(die: die)
                    .onTapGesture { onDieTapped(i) }
            }
        }
    }
}

// MARK: - Single Die

private struct SingleWatchDie: View {
    let die: Die
    @State private var scale: CGFloat = 1.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(die.kept ? Color.white : Color.white.opacity(0.85))
                .shadow(color: .black.opacity(0.3), radius: 2, x: 1, y: 1)

            PipLayout(value: die.value, qualifier: die.isQualifier)
        }
        .frame(width: 38, height: 38)
        .scaleEffect(scale)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(die.kept ? (die.isQualifier ? Color.blue : Color.black.opacity(0.3)) : Color.clear,
                        lineWidth: 2)
        )
        .onChange(of: die.value) { _, _ in
            animateLand()
        }
    }

    private func animateLand() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
            scale = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                scale = 1.0
            }
        }
    }
}

// MARK: - Pip Layout

private struct PipLayout: View {
    let value: Int
    let qualifier: Bool

    private var pipColor: Color {
        qualifier ? .blue : Color(white: 0.15)
    }

    var body: some View {
        switch value {
        case 1:
            pip.frame(maxWidth: .infinity, maxHeight: .infinity)
        case 2:
            VStack {
                HStack { pip; Spacer() }
                HStack { Spacer(); pip }
            }.padding(5)
        case 3:
            VStack {
                HStack { pip; Spacer() }
                HStack { Spacer(); pip; Spacer() }
                HStack { Spacer(); pip }
            }.padding(5)
        case 4:
            VStack {
                HStack { pip; Spacer(); pip }
                HStack { pip; Spacer(); pip }
            }.padding(5)
        case 5:
            VStack {
                HStack { pip; Spacer(); pip }
                HStack { Spacer(); pip; Spacer() }
                HStack { pip; Spacer(); pip }
            }.padding(5)
        case 6:
            VStack {
                HStack { pip; Spacer(); pip }
                HStack { pip; Spacer(); pip }
                HStack { pip; Spacer(); pip }
            }.padding(5)
        default:
            EmptyView()
        }
    }

    private var pip: some View {
        Circle()
            .fill(pipColor)
            .frame(width: 6, height: 6)
    }
}
