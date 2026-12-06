/// Why an auth action failed, independent of the backend that reported it.
///
/// The Data layer translates SDK errors into these cases; Presentation turns them into text.
enum AuthError: Error, Equatable {
    /// No auth backend is running (`GoogleService-Info.plist` is missing).
    case notConfigured

    // Google sign-in setup problems, as opposed to errors from Google itself.
    /// The backend config has no Google client ID.
    case googleNotConfigured
    /// The app doesn't register the redirect URL scheme for that client ID.
    case googleURLSchemeMissing
    /// The flow couldn't start or finish (no screen to present on, no ID token).
    case googleIncomplete
    /// Google reported an error.
    case googleFailed

    case network
    case userNotFound
    case invalidCredentials
    case accountExistsWithDifferentCredential
    case emailAlreadyInUse
    case weakPassword
    case passwordDoesNotMeetRequirements
    /// The sign-in method is turned off for this app in the backend.
    case signInMethodDisabled
    case invalidEmail
    case tooManyRequests
    case userDisabled
    /// A backend error without its own case, with the backend's description.
    case other(String)
    case unknown
}
