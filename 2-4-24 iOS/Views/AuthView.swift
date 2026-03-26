import SwiftUI
import ContactsUI

struct AuthView: View {
    @EnvironmentObject private var auth: AuthService
    @Environment(\.dismiss) private var dismiss

    @State private var phone = ""
    @State private var otp = ""
    @State private var displayName = ""
    @State private var step: Step = .phone
    @State private var showContactPicker = false

    enum Step { case phone, otp, displayName }

    // Palette — matches the rest of the app
    private let bgTop    = Color(red: 0.10, green: 0.06, blue: 0.03)
    private let bgBottom = Color(red: 0.20, green: 0.13, blue: 0.06)
    private let gold     = Color(red: 0.95, green: 0.78, blue: 0.25)

    var body: some View {
        ZStack {
            // Background
            LinearGradient(colors: [bgTop, bgBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            diceTexture

            RadialGradient(
                colors: [gold.opacity(0.07), .clear],
                center: UnitPoint(x: 0.5, y: 0.35),
                startRadius: 0,
                endRadius: 260
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            // Content
            VStack(spacing: 0) {
                Spacer()

                titleLockup
                    .padding(.bottom, 48)

                Group {
                    switch step {
                    case .phone:       phoneStep
                    case .otp:         otpStep
                    case .displayName: displayNameStep
                    }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal:   .move(edge: .leading).combined(with: .opacity)
                ))

                if let err = auth.authError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(Color(red: 1, green: 0.4, blue: 0.4))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .padding(.top, 12)
                }

                Spacer()

                // Back to home (guest mode)
                Button {
                    auth.isGuest = true
                    dismiss()
                } label: {
                    Text("← Back to home")
                        .font(.footnote)
                        .foregroundColor(.white.opacity(0.25))
                }
                .padding(.bottom, 32)
            }
            .padding(.horizontal, 28)
        }
        .sheet(isPresented: $showContactPicker) {
            ContactPickerView { selected in
                phone = selected
                showContactPicker = false
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - Dice texture (same as HomeView)

    private var diceTexture: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(decorations, id: \.idx) { d in
                    Text(d.symbol)
                        .font(.system(size: d.size))
                        .foregroundColor(.white)
                        .opacity(d.opacity)
                        .rotationEffect(.degrees(d.rot))
                        .position(x: geo.size.width * d.x, y: geo.size.height * d.y)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private let decorations: [(symbol: String, x: CGFloat, y: CGFloat, size: CGFloat, rot: Double, opacity: Double, idx: Int)] = [
        ("⚀", 0.08, 0.10, 52, -18, 0.05, 0),
        ("⚄", 0.88, 0.08, 64,  22, 0.04, 1),
        ("⚂", 0.05, 0.55, 38, -30, 0.05, 2),
        ("⚅", 0.92, 0.42, 76,   8, 0.04, 3),
        ("⚁", 0.14, 0.80, 44,  28, 0.04, 4),
        ("⚃", 0.85, 0.72, 56, -12, 0.04, 5),
    ]

    // MARK: - Title

    private var titleLockup: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Rectangle().fill(gold.opacity(0.4)).frame(height: 1)
                Image(systemName: "die.face.5.fill").font(.caption).foregroundColor(gold.opacity(0.6))
                Rectangle().fill(gold.opacity(0.4)).frame(height: 1)
            }
            .padding(.horizontal, 24)

            Text("2-4-24")
                .font(.system(size: 64, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(colors: [gold, .white, gold], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .shadow(color: gold.opacity(0.5), radius: 20, y: 4)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 3)

            Text("SIGN IN FOR MULTIPLAYER")
                .font(.system(size: 10, weight: .semibold))
                .tracking(3)
                .foregroundColor(.white.opacity(0.3))
        }
    }

    // MARK: - Steps

    private var phoneStep: some View {
        VStack(spacing: 14) {
            // Contact picker — primary
            Button { showContactPicker = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.fill").font(.title3)
                    Text("Choose from Contacts").font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(Color.white)
                .foregroundColor(.black)
                .cornerRadius(14)
            }

            // Divider
            HStack {
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
                Text("or type it in").font(.caption).foregroundColor(.white.opacity(0.25))
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
            }

            // Manual entry
            TextField("+1 (555) 000-0000", text: $phone)
                .keyboardType(.phonePad)
                .gameInputStyle()

            // Send code — green 3D button
            GameButton(title: "Send Code", icon: "message.fill", isLoading: auth.isLoading, style: .green) {
                sendOTP()
            }
            .disabled(phone.count < 10)
        }
    }

    private var otpStep: some View {
        VStack(spacing: 14) {
            Text("Code sent to \(phone)")
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .font(.subheadline)

            TextField("000000", text: $otp)
                .keyboardType(.numberPad)
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .gameInputStyle()
                .onChange(of: otp) { _, new in if new.count == 6 { verifyOTP() } }

            GameButton(title: "Verify", icon: "checkmark.circle.fill", isLoading: auth.isLoading, style: .green) {
                verifyOTP()
            }
            .disabled(otp.count != 6)

            Button("Change number") { withAnimation { step = .phone } }
                .font(.footnote)
                .foregroundColor(.white.opacity(0.3))
        }
    }

    private var displayNameStep: some View {
        VStack(spacing: 14) {
            Text("What should we call you?")
                .foregroundColor(.white.opacity(0.5))
                .font(.subheadline)

            TextField("Your name", text: $displayName)
                .gameInputStyle()

            GameButton(title: "Let's Play", icon: "dice.fill", isLoading: auth.isLoading, style: .amber) {
                saveDisplayName()
            }
            .disabled(displayName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    // MARK: - Actions

    private func sendOTP() {
        Task {
            do { try await auth.sendOTP(phone: phone) } catch { return }
            withAnimation { step = .otp }
        }
    }

    private func verifyOTP() {
        Task {
            do { try await auth.verifyOTP(phone: phone, code: otp) } catch { return }
            if auth.currentProfile == nil { withAnimation { step = .displayName } }
        }
    }

    private func saveDisplayName() {
        Task { try? await auth.setDisplayName(displayName) }
    }
}

// MARK: - Shared Input Style

private extension View {
    func gameInputStyle() -> some View {
        self
            .padding()
            .background(Color.white.opacity(0.08))
            .foregroundColor(.white)
            .tint(Color(red: 0.95, green: 0.78, blue: 0.25))
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.12)))
    }
}

// MARK: - Game-styled Button

private struct GameButton: View {
    let title: String
    let icon: String
    let isLoading: Bool
    let style: Style
    let action: () -> Void

    enum Style {
        case green, amber
        var shadow: Color {
            self == .green ? Color(red: 0.01, green: 0.38, blue: 0.15) : Color(red: 0.60, green: 0.28, blue: 0.00)
        }
        var gradient: [Color] {
            self == .green
                ? [Color(red: 0.18, green: 0.80, blue: 0.36), Color(red: 0.04, green: 0.62, blue: 0.24)]
                : [Color(red: 1.0, green: 0.60, blue: 0.08), Color(red: 0.9, green: 0.43, blue: 0.00)]
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(style.shadow).offset(y: 4)
                RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: style.gradient, startPoint: .top, endPoint: .bottom))
                HStack {
                    if isLoading { ProgressView().tint(.white) }
                    else { Label(title, systemImage: icon) }
                }
                .foregroundColor(.white)
                .font(.headline)
                .padding(.vertical, 16)
            }
            .frame(height: 54)
        }
    }
}

// MARK: - Contact Picker

/// Wraps CNContactPickerViewController. Zero permission prompts — OS handles privacy.
private struct ContactPickerView: UIViewControllerRepresentable {
    let onSelect: (String) -> Void

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        picker.predicateForSelectionOfProperty = NSPredicate(format: "key == 'phoneNumbers'")
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    class Coordinator: NSObject, CNContactPickerDelegate {
        let onSelect: (String) -> Void
        init(onSelect: @escaping (String) -> Void) { self.onSelect = onSelect }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect property: CNContactProperty) {
            guard let n = property.value as? CNPhoneNumber else { return }
            onSelect(e164(n.stringValue))
        }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            guard let n = contact.phoneNumbers.first?.value else { return }
            onSelect(e164(n.stringValue))
        }

        private func e164(_ raw: String) -> String {
            let digits = raw.filter(\.isNumber)
            if raw.hasPrefix("+") { return "+\(digits)" }
            if digits.count == 10  { return "+1\(digits)" }
            return "+\(digits)"
        }
    }
}
