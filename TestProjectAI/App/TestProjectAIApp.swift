//
//  TestProjectAIApp.swift
//  TestProjectAI
//
//  Created by користувач on 04/12/2026.
//

import SwiftUI

@main
struct TestProjectAIApp: App {
    @State private var auth: AuthService

    init() {
        // Composition root: the only place that picks the Firebase implementation.
        FirebaseBootstrap.configureIfPossible()
        let repository: AuthRepository? = FirebaseBootstrap.isConfigured ? FirebaseAuthRepository() : nil
        _auth = State(initialValue: AuthService(repository: repository))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(auth)
                .onOpenURL { url in
                    // Google Sign-In returns to the app through its reversed-client-ID URL scheme.
                    _ = FirebaseAuthRepository.handle(url: url)
                }
        }
    }
}
