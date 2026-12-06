/// What the auth feature needs from an identity backend. `FirebaseAuthRepository` implements it.
///
/// Every method throws `AuthError`, never a backend-specific error.
protocol AuthRepository: AnyObject {
    /// Calls `handler` with the stored session at launch, then on every sign-in and sign-out.
    /// A new call replaces the previous handler. Observation ends when the repository is released.
    func observeAuthState(_ handler: @escaping (AuthUser?) -> Void)

    /// Creates the account and signs it in.
    func createAccount(email: String, password: String) async throws -> AuthUser
    func signIn(email: String, password: String) async throws
    func sendPasswordReset(email: String) async throws

    /// Runs the Google account flow and signs in with the result.
    /// Returns `false` if the player cancelled it.
    func signInWithGoogle() async throws -> Bool

    /// Signs out everywhere, so the next Google sign-in offers the account picker again.
    func signOut() throws

    /// Sets the display name of `uid`. Returns the updated user, or `nil` if `uid` isn't signed in anymore.
    func updateDisplayName(_ name: String, forUserID uid: String) async throws -> AuthUser?
}
