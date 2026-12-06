import Foundation
import UIKit
import FirebaseAuth
import FirebaseCore
import GoogleSignIn

/// `AuthRepository` backed by Firebase Auth, with Google accounts through GoogleSignIn.
///
/// The only place that talks to those SDKs. Their errors are translated into `AuthError` here.
final class FirebaseAuthRepository: AuthRepository {
    private var listener: AuthStateDidChangeListenerHandle?

    /// Create only after `FirebaseBootstrap.configureIfPossible()` has configured Firebase.
    init() {}

    isolated deinit {
        if let listener { Auth.auth().removeStateDidChangeListener(listener) }
    }

    func observeAuthState(_ handler: @escaping (AuthUser?) -> Void) {
        if let listener { Auth.auth().removeStateDidChangeListener(listener) }
        // Fires once at launch with the persisted session (if any), then on every sign-in/out.
        // Firebase calls it on the main thread.
        listener = Auth.auth().addStateDidChangeListener { _, user in
            MainActor.assumeIsolated {
                handler(user.map { AuthUser($0) })
            }
        }
    }

    func createAccount(email: String, password: String) async throws -> AuthUser {
        try await translatingErrors {
            AuthUser(try await Auth.auth().createUser(withEmail: email, password: password).user)
        }
    }

    func signIn(email: String, password: String) async throws {
        try await translatingErrors {
            _ = try await Auth.auth().signIn(withEmail: email, password: password)
        }
    }

    func sendPasswordReset(email: String) async throws {
        try await translatingErrors {
            try await Auth.auth().sendPasswordReset(withEmail: email)
        }
    }

    /// Shows Google's account picker, then signs in to Firebase with the Google credential.
    func signInWithGoogle() async throws -> Bool {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.googleNotConfigured
        }
        // GoogleSignIn raises an uncatchable exception if the redirect URL scheme isn't registered,
        // e.g. when GoogleService-Info.plist comes from another Firebase project than Config/Info.plist.
        guard Self.hasURLScheme(Self.reversedClientID(clientID)) else {
            throw AuthError.googleURLSchemeMissing
        }
        guard let presenter = Self.topViewController() else {
            throw AuthError.googleIncomplete
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        } catch let error as NSError where error.domain == kGIDSignInErrorDomain
                                            && error.code == GIDSignInError.canceled.rawValue {
            return false
        } catch {
            throw AuthError(error)
        }

        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthError.googleIncomplete
        }
        let credential = GoogleAuthProvider.credential(withIDToken: idToken,
                                                       accessToken: result.user.accessToken.tokenString)
        do {
            try await Auth.auth().signIn(with: credential)
        } catch {
            // Don't leave a half-finished Google session behind if Firebase refused it.
            GIDSignIn.sharedInstance.signOut()
            throw AuthError(error)
        }
        return true
    }

    func signOut() throws {
        do {
            try Auth.auth().signOut()
        } catch {
            throw AuthError(error)
        }
        GIDSignIn.sharedInstance.signOut()
    }

    func updateDisplayName(_ name: String, forUserID uid: String) async throws -> AuthUser? {
        guard let user = Auth.auth().currentUser, user.uid == uid else { return nil }
        let change = user.createProfileChangeRequest()
        change.displayName = name
        try await translatingErrors {
            try await change.commitChanges()
        }
        return AuthUser(user)
    }

    /// Passes the redirect URL from Google's sign-in page back to the SDK.
    static func handle(url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    // MARK: Private

    private func translatingErrors<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch {
            throw AuthError(error)
        }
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
}

// MARK: - Mapping SDK types to the domain

private extension AuthUser {
    init(_ user: User) {
        self.init(uid: user.uid, email: user.email, displayName: user.displayName)
    }
}

private extension AuthError {
    init(_ error: Error) {
        if let error = error as? AuthError {
            self = error
            return
        }
        let nsError = error as NSError
        if Self.isNetworkError(nsError) {
            self = .network
            return
        }
        if nsError.domain == kGIDSignInErrorDomain {
            self = .googleFailed
            return
        }
        guard nsError.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: nsError.code) else {
            self = .unknown
            return
        }
        self = switch code {
        case .userNotFound: .userNotFound
        case .wrongPassword, .invalidCredential: .invalidCredentials
        case .accountExistsWithDifferentCredential: .accountExistsWithDifferentCredential
        case .emailAlreadyInUse: .emailAlreadyInUse
        case .weakPassword: .weakPassword
        case .passwordDoesNotMeetRequirements: .passwordDoesNotMeetRequirements
        case .operationNotAllowed: .signInMethodDisabled
        case .invalidEmail, .missingEmail: .invalidEmail
        case .networkError: .network
        case .tooManyRequests: .tooManyRequests
        case .userDisabled: .userDisabled
        default: .other(nsError.localizedDescription)
        }
    }

    /// Network failures from the Google flow arrive as NSURLErrorDomain errors, possibly wrapped.
    private static func isNetworkError(_ error: NSError) -> Bool {
        if error.domain == NSURLErrorDomain { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError { return isNetworkError(underlying) }
        return false
    }
}
