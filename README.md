# Prism Drop (TestProjectAI)

A falling-blocks puzzle game for iPhone and iPad, built with SwiftUI. Players sign in with Firebase Authentication before playing.

## Requirements

- Xcode 27.2 or later
- iOS 27.2 or later (iPhone, iPad)

## Firebase setup

The app needs a Firebase project. Its config file, `GoogleService-Info.plist`, is **not** committed to git (it's listed in `.gitignore`), so each developer adds their own copy. Without it, the app builds and launches, but it shows a "Firebase isn't configured" screen instead of the game.

1. Open the [Firebase console](https://console.firebase.google.com) and create a project (Google Analytics is optional).
2. **Add app → iOS**, and enter the bundle ID `com.test.TestProjectAI`. You can skip the SDK and init steps, because the project already includes them.
3. Download `GoogleService-Info.plist` and put it in `TestProjectAI/Resources/`. The source folder is synced with Xcode, so the file is bundled automatically.
4. In **Build → Authentication → Sign-in method**, enable **Email/Password** and **Google**. For Google, pick a support email.
5. Download `GoogleService-Info.plist` again after enabling Google: only then does it contain `CLIENT_ID` and `REVERSED_CLIENT_ID`.
6. Build and run. You should see the log-in screen.

### Google Sign-In URL scheme

Google returns to the app through a URL scheme equal to the plist's `REVERSED_CLIENT_ID`. It's declared in `Config/Info.plist`, which Xcode merges into the generated Info.plist. It isn't a secret: it ships inside every app build. If you connect the app to a **different** Firebase project, replace the scheme there with that project's `REVERSED_CLIENT_ID`.

### Password reset emails

Firebase sends reset emails from `noreply@<project-id>.firebaseapp.com`. They often land in spam the first time.

## Project layout

Code is grouped by feature, and each feature is split into Clean Architecture layers:

```
TestProjectAI/
  App/                    App entry (composition root) and the root view
  Features/
    Auth/
      Domain/             AuthUser, AuthError, AuthRepository protocol, AuthService
      Data/               FirebaseAuthRepository (Firebase + GoogleSignIn), FirebaseBootstrap
      Presentation/       AuthView, FirebaseSetupView, error messages
    Game/
      Domain/             GameEngine, pieces, effect state
      Presentation/       GameView, BoardView
  Shared/Presentation/    Visuals used by several features
  Resources/              Asset catalog, your GoogleService-Info.plist
Config/Info.plist         Info.plist keys build settings can't express
```

Dependencies point inward: Presentation and Data depend on Domain, and Domain depends on neither. Only `Data/` imports Firebase or GoogleSignIn, and only `App/` chooses the implementation. Xcode syncs the whole `TestProjectAI/` folder, so new files and folders need no project changes.

## Dependencies

All dependencies come through Swift Package Manager:

- [firebase-ios-sdk](https://github.com/firebase/firebase-ios-sdk) 12.x: `FirebaseAuth`, `FirebaseFirestore`
- [GoogleSignIn-iOS](https://github.com/google/GoogleSignIn-iOS) 10.x: `GoogleSignIn`
