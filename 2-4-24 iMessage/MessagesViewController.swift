import UIKit
import Messages
import SwiftUI
import TwoFourTwentyFour

/// iMessage extension entry point.
///
/// Compact mode shows the current game state (your dice if rolling, masked opponent scores).
/// Tapping Roll or Bank sends an updated message bubble carrying game_id + turn_id as URL params.
/// Game state lives in Supabase — the message is just a deep link, not a payload.
///
/// Non-app recipients see a summary card with App Store link.
final class MessagesViewController: MSMessagesAppViewController {

    // MARK: - State

    private var gameId: UUID?
    private var turnId: UUID?
    private var hostingController: UIHostingController<AnyView>?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        parseMessage(conversation.selectedMessage)
        presentInterface(for: presentationStyle)
    }

    override func didResignActive(with conversation: MSConversation) {
        super.didResignActive(with: conversation)
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.willTransition(to: presentationStyle)
        presentInterface(for: presentationStyle)
    }

    // MARK: - Message Parsing

    private func parseMessage(_ message: MSMessage?) {
        guard let url = message?.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return
        }
        let items = components.queryItems ?? []
        func param(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        if let gid = param("game_id").flatMap({ UUID(uuidString: $0) }) { gameId = gid }
        if let tid = param("turn_id").flatMap({ UUID(uuidString: $0) }) { turnId = tid }
    }

    // MARK: - Interface

    private func presentInterface(for style: MSMessagesAppPresentationStyle) {
        removeCurrentChild()

        let content: AnyView
        if let gameId {
            content = AnyView(
                iMessageGameView(
                    gameId: gameId,
                    turnId: turnId,
                    onSendMessage: { [weak self] newGameId, newTurnId in
                        self?.sendGameMessage(gameId: newGameId, turnId: newTurnId)
                    },
                    onRequestExpansion: { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                )
            )
        } else {
            content = AnyView(iMessageInviteView(
                onOpenApp: { [weak self] in
                    self?.requestPresentationStyle(.expanded)
                },
                onOpenURL: { [weak self] url in
                    self?.extensionContext?.open(url)
                }
            ))
        }

        let hc = UIHostingController(rootView: content)
        addChild(hc)
        view.addSubview(hc.view)
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hc.view.topAnchor.constraint(equalTo: view.topAnchor),
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        hc.didMove(toParent: self)
        hostingController = hc
    }

    private func removeCurrentChild() {
        hostingController?.willMove(toParent: nil)
        hostingController?.view.removeFromSuperview()
        hostingController?.removeFromParent()
        hostingController = nil
    }

    // MARK: - Send Message

    private func sendGameMessage(gameId: UUID, turnId: UUID) {
        guard let conversation = activeConversation else { return }

        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "game_id", value: gameId.uuidString),
            URLQueryItem(name: "turn_id", value: turnId.uuidString)
        ]
        guard let url = components.url else { return }

        let layout = MSMessageTemplateLayout()
        layout.caption = "2-4-24 — Your turn"
        layout.subcaption = "Tap to roll"
        layout.trailingCaption = "🎲"

        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        message.url = url
        message.layout = layout
        message.summaryText = "Sent a 2-4-24 move"

        conversation.insert(message)
    }
}

// MARK: - SwiftUI Views

private struct iMessageGameView: View {
    let gameId: UUID
    let turnId: UUID?
    let onSendMessage: (UUID, UUID) -> Void
    let onRequestExpansion: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label("2-4-24", systemImage: "dice.fill")
                    .font(.headline.bold())
                Spacer()
                Button("Open") { onRequestExpansion() }
                    .font(.caption)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            Text("Game: \(gameId.uuidString.prefix(8))…")
                .font(.caption)
                .foregroundColor(.secondary)

            Spacer()

            Text("Open the full app to play your turn.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding()

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}

private struct iMessageInviteView: View {
    let onOpenApp: () -> Void
    let onOpenURL: (URL) -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "dice.fill")
                .font(.largeTitle)
                .foregroundColor(.blue)
            Text("2-4-24")
                .font(.title3.bold())
            Text("A multiplayer dice game.\nQualify with a 2 and a 4, then bank your score.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button("Download on the App Store") {
                // TODO: Replace with real App Store link
                if let url = URL(string: "https://apps.apple.com/") {
                    onOpenURL(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .font(.subheadline)

            Button("Open Game") { onOpenApp() }
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}
