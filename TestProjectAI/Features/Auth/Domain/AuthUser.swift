/// The signed-in player, as the app needs it.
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
