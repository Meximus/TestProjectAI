import Foundation
import UIKit
import FirebaseAuth
import FirebaseCore
import GoogleSignIn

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

    /// Shows Google's account picker, then signs in to Firebase with the Google credential.
    ///
    /// Returns `false` if the player cancelled the Google sheet; that is not an error.
    @discardableResult
    func signInWithGoogle() async throws -> Bool {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw GoogleSignInSetupError.missingClientID
        }
        // GoogleSignIn raises an uncatchable exception if the redirect URL scheme isn't registered,
        // e.g. when GoogleService-Info.plist comes from another Firebase project than Config/Info.plist.
        guard Self.hasURLScheme(Self.reversedClientID(clientID)) else {
            throw GoogleSignInSetupError.missingURLScheme
        }
        guard let presenter = Self.topViewController() else {
            throw GoogleSignInSetupError.noPresenter
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        } catch let error as NSError where error.domain == kGIDSignInErrorDomain
                                            && error.code == GIDSignInError.canceled.rawValue {
            return false
        }

        guard let idToken = result.user.idToken?.tokenString else {
            throw GoogleSignInSetupError.missingIDToken
        }
        let credential = GoogleAuthProvider.credential(withIDToken: idToken,
                                                       accessToken: result.user.accessToken.tokenString)
        do {
            try await Auth.auth().signIn(with: credential)
        } catch {
            // Don't leave a half-finished Google session behind if Firebase refused it.
            GIDSignIn.sharedInstance.signOut()
            throw error
        }
        return true
    }

    /// Signs out of Firebase and of Google, so the next Google sign-in offers the account picker again.
    func signOut() throws {
        try Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
    }

    /// Passes the redirect URL from Google's sign-in page back to the SDK.
    static func handle(url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.filter { $0.activationState == .foregroundActive }.flatMap(\.windows).first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }

    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc"
    private static func reversedClientID(_ clientID: String) -> String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    private static func hasURLScheme(_ scheme: String) -> Bool {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
            .contains { $0.caseInsensitiveCompare(scheme) == .orderedSame }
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

/// Setup problems with Google sign-in, as opposed to errors from Google or Firebase.
enum GoogleSignInSetupError: Error {
    case missingClientID, missingURLScheme, noPresenter, missingIDToken
}

extension AuthService {
    /// Network failures from the Google flow arrive as NSURLErrorDomain errors, possibly wrapped.
    private static func isNetworkError(_ error: NSError) -> Bool {
        if error.domain == NSURLErrorDomain { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError { return isNetworkError(underlying) }
        return false
    }

    enum ErrorContext { case logIn, signUp, reset, google, other }

    /// A short, human-readable message for an error thrown by the actions above.
    static func message(for error: Error, context: ErrorContext = .other) -> String {
        if let setup = error as? GoogleSignInSetupError {
            switch setup {
            case .missingClientID:
                return "Google sign-in isn't set up. Enable the Google provider in Firebase and re-download GoogleService-Info.plist."
            case .missingURLScheme:
                return "Google sign-in isn't set up. Put this Firebase project's REVERSED_CLIENT_ID in Config/Info.plist (see README)."
            case .noPresenter, .missingIDToken:
                return "Google sign-in couldn't finish. Please try again."
            }
        }
        let nsError = error as NSError
        if Self.isNetworkError(nsError) {
            return "No connection. Check your internet and try again."
        }
        if nsError.domain == kGIDSignInErrorDomain {
            return "Google sign-in failed. Please try again."
        }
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
        case .accountExistsWithDifferentCredential:
            return "This email is registered with a password. Log in with your email and password."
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
