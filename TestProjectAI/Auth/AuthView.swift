import SwiftUI

/// Log in, sign up and password reset, in the game's visual style.
struct AuthView: View {
    let auth: AuthService

    private enum Mode { case logIn, signUp, reset }
    private enum Field: Hashable { case name, email, password }

    @State private var mode: Mode = .logIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var isGoogleWorking = false
    @State private var errorMessage: String?
    @State private var resetSentTo: String?
    @FocusState private var focus: Field?

    var body: some View {
        ZStack {
            AnimatedBackground().ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    PrismTitle(size: 40)
                    Text(subtitle)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.75))

                    fields

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.opacity)
                    }

                    if mode == .reset, let resetSentTo {
                        Label("If an account exists for \(resetSentTo), we've sent a reset link. Check your inbox and spam folder.", systemImage: "envelope.badge.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.mint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.opacity)
                    }

                    primaryButton
                    if mode != .reset {
                        orDivider
                        googleButton
                    }
                    secondaryLinks
                }
                .padding(28)
                .frame(maxWidth: 380)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.pink, .purple, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 1.5))
                .shadow(color: .purple.opacity(0.5), radius: 30)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.center)
        }
        .animation(.easeInOut(duration: 0.2), value: mode)
        .animation(.easeInOut(duration: 0.2), value: errorMessage)
        .animation(.easeInOut(duration: 0.2), value: resetSentTo)
        .disabled(isWorking)
    }

    // MARK: Pieces

    private var subtitle: String {
        switch mode {
        case .logIn: "Log in to play and keep your results."
        case .signUp: "Create an account to start playing."
        case .reset: "We'll email you a link to reset your password."
        }
    }

    @ViewBuilder private var fields: some View {
        VStack(spacing: 12) {
            if mode == .signUp {
                inputField("Display name", text: $name, field: .name)
                    .textContentType(.nickname)
                    .textInputAutocapitalization(.words)
            }
            inputField("Email", text: $email, field: .email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if mode != .reset {
                inputField("Password", text: $password, field: .password, secure: true)
                    .textContentType(mode == .signUp ? .newPassword : .password)
            }
        }
    }

    private func inputField(_ title: String, text: Binding<String>, field: Field, secure: Bool = false) -> some View {
        Group {
            if secure {
                SecureField(title, text: text)
            } else {
                TextField(title, text: text)
            }
        }
        .focused($focus, equals: field)
        .submitLabel(field == lastField ? .go : .next)
        .onSubmit { advance(from: field) }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(.white.opacity(focus == field ? 0.45 : 0.15), lineWidth: 1))
        .foregroundStyle(.white)
    }

    private var primaryButton: some View {
        Button(action: submit) {
            ZStack {
                Text(primaryTitle).opacity(isWorking && !isGoogleWorking ? 0 : 1)
                if isWorking && !isGoogleWorking { ProgressView().tint(.white) }
            }
            .font(.system(size: 20, weight: .heavy, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing), in: Capsule())
            .shadow(color: .pink.opacity(0.6), radius: 12)
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(!canSubmit)
        .opacity(canSubmit ? 1 : 0.5)
    }

    private var orDivider: some View {
        HStack(spacing: 10) {
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
            Text("or").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.55))
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
        }
    }

    private var googleButton: some View {
        Button(action: signInWithGoogle) {
            HStack(spacing: 10) {
                Text("G")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.blue, .red, .yellow, .green],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 26, height: 26)
                    .background(.white, in: Circle())
                Text("Continue with Google")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                if isGoogleWorking { ProgressView().tint(.white) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(.white.opacity(0.1), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 1))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
        .accessibilityLabel("Continue with Google")
    }

    @ViewBuilder private var secondaryLinks: some View {
        VStack(spacing: 10) {
            switch mode {
            case .logIn:
                link("Forgot password?") { switchMode(to: .reset) }
                link("No account? Sign up") { switchMode(to: .signUp) }
            case .signUp:
                link("Already have an account? Log in") { switchMode(to: .logIn) }
            case .reset:
                link("Back to log in") { switchMode(to: .logIn) }
            }
        }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.cyan)
    }

    // MARK: Logic

    private var primaryTitle: String {
        switch mode {
        case .logIn: "Log in"
        case .signUp: "Sign up"
        case .reset: "Send reset link"
        }
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSubmit: Bool {
        guard !isWorking, !trimmedEmail.isEmpty else { return false }
        switch mode {
        case .logIn: return !password.isEmpty
        case .signUp: return !password.isEmpty && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .reset: return true
        }
    }

    private var lastField: Field { mode == .reset ? .email : .password }

    private func advance(from field: Field) {
        switch (mode, field) {
        case (.signUp, .name): focus = .email
        case (.logIn, .email), (.signUp, .email): focus = .password
        default: submit()
        }
    }

    private func switchMode(to newMode: Mode) {
        mode = newMode
        errorMessage = nil
        resetSentTo = nil
        password = ""
    }

    private func signInWithGoogle() {
        guard !isWorking else { return }
        focus = nil
        errorMessage = nil
        resetSentTo = nil
        isWorking = true
        isGoogleWorking = true
        Task {
            defer { isWorking = false; isGoogleWorking = false }
            do {
                // `false` means the player cancelled the Google sheet: stay here quietly.
                try await auth.signInWithGoogle()
            } catch {
                let message = AuthService.message(for: error, context: .google)
                errorMessage = message
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private func submit() {
        guard canSubmit else { return }
        focus = nil
        errorMessage = nil
        resetSentTo = nil
        isWorking = true
        let mode = mode, email = trimmedEmail, password = password, name = name
        Task {
            defer { isWorking = false }
            do {
                switch mode {
                case .logIn:
                    try await auth.signIn(email: email, password: password)
                case .signUp:
                    try await auth.signUp(name: name, email: email, password: password)
                case .reset:
                    try await auth.sendPasswordReset(email: email)
                    resetSentTo = email
                }
            } catch {
                let context: AuthService.ErrorContext = switch mode {
                case .logIn: .logIn
                case .signUp: .signUp
                case .reset: .reset
                }
                let message = AuthService.message(for: error, context: context)
                errorMessage = message
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}
