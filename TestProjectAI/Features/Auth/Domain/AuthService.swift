import Foundation
import Observation

/// The app's auth state and actions. Views talk to this; it talks to an `AuthRepository`.
@Observable
final class AuthService {
    enum State: Equatable {
        /// No auth backend is running (`GoogleService-Info.plist` is missing).
        case unconfigured
        /// Waiting for the backend to report the stored session at launch.
        case loading
        case signedOut
        case signedIn(AuthUser)
    }

    private(set) var state: State

    @ObservationIgnored private let repository: AuthRepository?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isApplyingName = false

    /// Pass `nil` when the backend isn't configured; the state is then `.unconfigured`.
    init(repository: AuthRepository?, defaults: UserDefaults = .standard) {
        self.repository = repository
        self.defaults = defaults
        guard let repository else {
            state = .unconfigured
            return
        }
        state = .loading
        repository.observeAuthState { [weak self] user in
            self?.update(from: user)
        }
    }

    // MARK: Actions

    /// Creates the account, then sets the display name.
    ///
    /// Only account creation can throw. The moment it succeeds the player is signed in and the
    /// auth screen is gone, so a failed name update is remembered and retried instead
    /// (see `applyPendingDisplayName`).
    func signUp(name: String, email: String, password: String) async throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = try await requireRepository().createAccount(email: email, password: password)
        defaults.set(trimmedName, forKey: Self.pendingNameKey(user.uid))
        await applyPendingDisplayName(forUserID: user.uid)
    }

    func signIn(email: String, password: String) async throws {
        try await requireRepository().signIn(email: email, password: password)
    }

    func sendPasswordReset(email: String) async throws {
        try await requireRepository().sendPasswordReset(email: email)
    }

    /// Returns `false` if the player cancelled the Google sheet; that is not an error.
    @discardableResult
    func signInWithGoogle() async throws -> Bool {
        try await requireRepository().signInWithGoogle()
    }

    func signOut() throws {
        try requireRepository().signOut()
    }

    // MARK: Private

    private func requireRepository() throws -> AuthRepository {
        guard let repository else { throw AuthError.notConfigured }
        return repository
    }

    private func update(from user: AuthUser?) {
        if let user {
            state = .signedIn(user)
            if user.displayName?.isEmpty ?? true {
                Task { await applyPendingDisplayName(forUserID: user.uid) }
            }
        } else {
            state = .signedOut
        }
    }

    private static func pendingNameKey(_ uid: String) -> String { "auth.pendingDisplayName.\(uid)" }

    /// Saves a display name chosen at sign-up that hasn't reached the backend yet.
    private func applyPendingDisplayName(forUserID uid: String) async {
        let key = Self.pendingNameKey(uid)
        guard let repository, let name = defaults.string(forKey: key), !name.isEmpty, !isApplyingName else { return }
        isApplyingName = true
        defer { isApplyingName = false }
        do {
            guard let updated = try await repository.updateDisplayName(name, forUserID: uid) else { return }
            defaults.removeObject(forKey: key)
            // The state observer doesn't fire for profile changes, so refresh by hand.
            if case .signedIn(let current) = state, current.uid == updated.uid {
                state = .signedIn(updated)
            }
        } catch {
            // Keep the pending name; it's retried on the next sign-in or launch.
        }
    }
}
