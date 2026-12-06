import Foundation
import FirebaseCore

/// Starts Firebase, but only when `GoogleService-Info.plist` is bundled.
///
/// The plist is per developer and kept out of git (see README), so a fresh clone builds
/// without it. Calling `FirebaseApp.configure()` without the plist would crash, so the app
/// shows a setup screen instead.
enum FirebaseBootstrap {
    private(set) static var isConfigured = false

    static func configureIfPossible() {
        guard !isConfigured else { return }
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else { return }
        FirebaseApp.configure()
        isConfigured = true
    }
}
