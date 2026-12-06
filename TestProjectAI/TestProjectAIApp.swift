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
        FirebaseBootstrap.configureIfPossible()
        _auth = State(initialValue: AuthService())
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(auth)
        }
    }
}
