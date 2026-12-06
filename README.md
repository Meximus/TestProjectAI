# Prism Drop (TestProjectAI)

A falling-blocks puzzle game for iPhone and iPad, built with SwiftUI. Players sign in with Firebase Authentication before playing.

## Requirements

- Xcode 27.2 or later
- iOS 27.2 or later (iPhone, iPad)

## Firebase setup

The app needs a Firebase project. Its config file, `GoogleService-Info.plist`, is **not** committed to git (it's listed in `.gitignore`), so each developer adds their own copy. Without it, the app builds and launches, but it shows a "Firebase isn't configured" screen instead of the game.

1. Open the [Firebase console](https://console.firebase.google.com) and create a project (Google Analytics is optional).
2. **Add app → iOS**, and enter the bundle ID `com.test.TestProjectAI`. You can skip the SDK and init steps, because the project already includes them.
3. Download `GoogleService-Info.plist` and put it in the `TestProjectAI/` source folder, next to `TestProjectAIApp.swift`. The folder is synced with Xcode, so the file is bundled automatically.
4. In **Build → Authentication → Sign-in method**, enable **Email/Password**.
5. Build and run. You should see the log-in screen.

### Password reset emails

Firebase sends reset emails from `noreply@<project-id>.firebaseapp.com`. They often land in spam the first time.

## Dependencies

All dependencies come through Swift Package Manager:

- [firebase-ios-sdk](https://github.com/firebase/firebase-ios-sdk) 12.x: `FirebaseAuth`, `FirebaseFirestore`
