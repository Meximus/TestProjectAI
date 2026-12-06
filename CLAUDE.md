# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Prism Drop: a SwiftUI falling-blocks game for iPhone and iPad (iOS 27.2+, Xcode 27.2+). Players must sign in with Firebase Auth (email/password or Google) before playing. Firebase setup, the Google URL scheme and the folder layout are explained in @README.md.

## Build and run

On this machine the active developer directory is Command Line Tools, so `xcodebuild` and `xcrun simctl` fail unless every Xcode command is prefixed with `DEVELOPER_DIR`:

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project TestProjectAI.xcodeproj -scheme TestProjectAI \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "${TMPDIR:-/tmp}/work-dd" build 2>&1 | grep -E "error:|BUILD"
```

- To run on a simulator (all commands with the same `DEVELOPER_DIR` prefix): find a booted device with `xcrun simctl list devices booted`, build with `-destination 'id=<udid>'`, then:
  ```
  xcrun simctl install <udid> "${TMPDIR:-/tmp}/work-dd/Build/Products/Debug-iphonesimulator/TestProjectAI.app"
  xcrun simctl launch <udid> com.test.TestProjectAI
  xcrun simctl io <udid> screenshot <output.png>
  ```
- The app is iOS-only (`SUPPORTED_PLATFORMS = iphoneos iphonesimulator`). There is no test target and no linter yet.
- Dependencies come from SPM: firebase-ios-sdk 12.x and GoogleSignIn-iOS 10.x. They are declared in `TestProjectAI.xcodeproj/project.xcproj` and pinned in `TestProjectAI.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

## Project file and sources

- `project.xcproj` is Xcode's JSON-style project format, not the classic `.pbxproj`. The `TestProjectAI/` folder is synced as a whole, so adding, moving or deleting files and folders under it needs no project edits.
- The target's Info.plist is generated from build settings (`INFOPLIST_KEY_*`). `Config/Info.plist` is merged in and holds only what build settings can't express, currently the Google `CFBundleURLTypes`.
- `TestProjectAI/Resources/GoogleService-Info.plist` belongs to each developer and is gitignored. Never commit it. Without it, the app shows `FirebaseSetupView` instead of crashing.
- Build settings: Swift 5 language mode, **default actor isolation = MainActor**, approachable concurrency. Code is MainActor unless marked otherwise.

## Architecture

Feature-first Clean Architecture: `App/`, `Features/<Feature>/{Domain,Data,Presentation}/`, `Shared/Presentation/`, `Resources/`. Put new code in the layer it belongs to.

- **Dependencies point inward.** Domain imports neither SwiftUI nor Firebase/GoogleSignIn/UIKit. Only `Data/` talks to SDKs, and it translates their errors into domain errors.
- **`App/TestProjectAIApp` is the composition root.** It calls `FirebaseBootstrap.configureIfPossible()`, creates `FirebaseAuthRepository` only when Firebase is configured (otherwise passes `nil`, which gives the `.unconfigured` state), and injects `AuthService` with `.environment`. It also forwards `onOpenURL` to GoogleSignIn.
- **Auth.** `AuthService` (Domain, `@Observable`) holds `State` (`unconfigured`, `loading`, `signedOut`, `signedIn(AuthUser)`) and works only through the `AuthRepository` protocol. Every repository method throws `AuthError`. Presentation turns that into text with `AuthErrorMessage.text(for:context:)`. A display name chosen at sign-up is kept in UserDefaults until it reaches Firebase, and retried at the next sign-in or launch. `ContentView` is the auth gate: it switches on `auth.state`.
- **Game.** `GameEngine` (Domain, `@Observable`) runs its own ~8 ms `Task` loop (`tick()`), with gravity, lock delay and a shuffled-bag piece queue. Views react to the engine's `*Event` counters (`moveEvent`, `clearEvent` and so on) with `.sensoryFeedback`. Animation data lives in `effects: EffectState`, which is `@ObservationIgnored` on purpose: `BoardView` redraws every frame in `TimelineView(.animation)` + `Canvas` and reads it directly. Everything is based on timestamps, so a frame is a pure function of the current time. Don't make per-frame state observable, and prune anything that grows.
- `Shared/Presentation/Decor.swift` holds visuals used by several features (`AnimatedBackground`, `PrismTitle`, `GlassCard`, `PiecePreview`).

## Workflow

- Work is tracked in Jira project **SCRUM**. `/work SCRUM-<n>` runs the whole pipeline: plan, branch, `code-reviewer` agent, build, PR, `claude-review` status, Jira update. Details are in `.claude/skills/work/SKILL.md`.
- Branch protection on `main` requires the `claude-review` status check. Never merge or approve PRs, never push to `main`, never force-push. The user reviews and merges.
- Renaming the app or project to "Prism Drop" is a separate decision. It affects the bundle ID, Firebase and the Google URL scheme.
