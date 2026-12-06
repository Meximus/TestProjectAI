/// Which screen action failed; a few messages read differently depending on it.
enum AuthErrorContext { case logIn, signUp, reset, google, other }

/// Short, human-readable messages for errors thrown by `AuthService`.
enum AuthErrorMessage {
    static func text(for error: Error, context: AuthErrorContext = .other) -> String {
        guard let error = error as? AuthError else { return "Something went wrong. Please try again." }
        switch error {
        case .notConfigured:
            return "Firebase isn't configured. See the README for the steps."
        case .googleNotConfigured:
            return "Google sign-in isn't set up. Enable the Google provider in Firebase and re-download GoogleService-Info.plist."
        case .googleURLSchemeMissing:
            return "Google sign-in isn't set up. Put this Firebase project's REVERSED_CLIENT_ID in Config/Info.plist (see README)."
        case .googleIncomplete:
            return "Google sign-in couldn't finish. Please try again."
        case .googleFailed:
            return "Google sign-in failed. Please try again."
        case .network:
            return "No connection. Check your internet and try again."
        case .userNotFound:
            // Only reported when email enumeration protection is off in the Firebase project.
            return context == .reset ? "No account found for this email." : "No account found for this email. Sign up instead?"
        case .invalidCredentials:
            // With email enumeration protection on (the default for new projects) Firebase reports
            // both a wrong password and an unknown email this way.
            return "Email or password is incorrect."
        case .accountExistsWithDifferentCredential:
            return "This email is registered with a password. Log in with your email and password."
        case .emailAlreadyInUse:
            return "An account with this email already exists. Try logging in."
        case .weakPassword:
            return "Password is too weak. Use at least 6 characters."
        case .passwordDoesNotMeetRequirements:
            return "Password doesn't meet the requirements. Try a longer one with letters and numbers."
        case .signInMethodDisabled:
            return "Email sign-in isn't enabled for this app yet (Firebase console → Authentication → Sign-in method)."
        case .invalidEmail:
            return "Enter a valid email address."
        case .tooManyRequests:
            return "Too many attempts. Wait a moment and try again."
        case .userDisabled:
            return "This account has been disabled."
        case .other(let description):
            return description
        case .unknown:
            return "Something went wrong. Please try again."
        }
    }
}
