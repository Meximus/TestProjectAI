import Foundation
import FirebaseAuth

/// The signed-in player, as the UI needs it.
struct AuthUser: Equatable {
    let uid: String
    let email: String?
    let displayName: String?

    /// Display name, falling back to the part of the email before "@".
    var name: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return email?.split(separator: "@").first.map(String.init) ?? "Player"
    }
}

/// Wraps Firebase Auth so views never talk to the SDK directly.
@Observable
final class AuthService {
    enum State: Equatable {
        /// `GoogleService-Info.plist` is missing, so Firebase isn't running.
        case unconfigured
        /// Waiting for Firebase to report the stored session at launch.
        case loading
        case signedOut
        case signedIn(AuthUser)
    }

    private(set) var state: State

    @ObservationIgnored private var listener: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var isApplyingName = false

    init() {
        guard FirebaseBootstrap.isConfigured else {
            state = .unconfigured
            return
        }
        state = .loading
        // Fires once at launch with the persisted session (if any), then on every sign-in/out.
        // Firebase calls it on the main thread.
        listener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            MainActor.assumeIsolated {
                self?.update(from: user)
            }
        }
    }

    isolated deinit {
        if let listener { Auth.auth().removeStateDidChangeListener(listener) }
    }

    // MARK: Actions

    /// Creates the account, then sets the display name.
    ///
    /// Only account creation can throw. The moment it succeeds the player is signed in and the
    /// auth screen is gone, so a failed name update is remembered and retried instead
    /// (see `applyPendingDisplayName`).
    func signUp(name: String, email: String, password: String) async throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        UserDefaults.standard.set(trimmedName, forKey: Self.pendingNameKey(result.user.uid))
        await applyPendingDisplayName(for: result.user)
    }

    func signIn(email: String, password: String) async throws {
        try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func sendPasswordReset(email: String) async throws {
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    func signOut() throws {
        try Auth.auth().signOut()
    }

    // MARK: Private

    private func update(from user: User?) {
        if let user {
            state = .signedIn(AuthUser(uid: user.uid, email: user.email, displayName: user.displayName))
            if user.displayName?.isEmpty ?? true {
                Task { await applyPendingDisplayName(for: user) }
            }
        } else {
            state = .signedOut
        }
    }

    private static func pendingNameKey(_ uid: String) -> String { "auth.pendingDisplayName.\(uid)" }

    /// Saves a display name chosen at sign-up that hasn't reached Firebase yet.
    private func applyPendingDisplayName(for user: User) async {
        let key = Self.pendingNameKey(user.uid)
        guard let name = UserDefaults.standard.string(forKey: key), !name.isEmpty, !isApplyingName else { return }
        isApplyingName = true
        defer { isApplyingName = false }
        let change = user.createProfileChangeRequest()
        change.displayName = name
        do {
            try await change.commitChanges()
            UserDefaults.standard.removeObject(forKey: key)
            // The state listener doesn't fire for profile changes, so refresh by hand.
            if let current = Auth.auth().currentUser, current.uid == user.uid {
                state = .signedIn(AuthUser(uid: current.uid, email: current.email, displayName: current.displayName))
            }
        } catch {
            // Keep the pending name; it's retried on the next sign-in or launch.
        }
    }
}

// MARK: - Error messages

extension AuthService {
    enum ErrorContext { case logIn, signUp, reset, other }

    /// A short, human-readable message for an error thrown by the actions above.
    static func message(for error: Error, context: ErrorContext = .other) -> String {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: nsError.code) else {
            return "Something went wrong. Please try again."
        }
        switch code {
        case .userNotFound:
            // Only reported when email enumeration protection is off in the Firebase project.
            return context == .reset ? "No account found for this email." : "No account found for this email. Sign up instead?"
        case .wrongPassword, .invalidCredential:
            // With email enumeration protection on (the default for new projects) Firebase reports
            // both a wrong password and an unknown email as `invalidCredential`.
            return "Email or password is incorrect."
        case .emailAlreadyInUse:
            return "An account with this email already exists. Try logging in."
        case .weakPassword:
            return "Password is too weak. Use at least 6 characters."
        case .passwordDoesNotMeetRequirements:
            return "Password doesn't meet the requirements. Try a longer one with letters and numbers."
        case .operationNotAllowed:
            return "Email sign-in isn't enabled for this app yet (Firebase console → Authentication → Sign-in method)."
        case .invalidEmail, .missingEmail:
            return "Enter a valid email address."
        case .networkError:
            return "No connection. Check your internet and try again."
        case .tooManyRequests:
            return "Too many attempts. Wait a moment and try again."
        case .userDisabled:
            return "This account has been disabled."
        default:
            return nsError.localizedDescription
        }
    }
}
