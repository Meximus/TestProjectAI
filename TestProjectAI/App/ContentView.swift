//
//  ContentView.swift
//  TestProjectAI
//
//  Created by користувач on 04/12/2026.
//

import SwiftUI

/// Auth gate: the game is reachable only while a player is signed in.
struct ContentView: View {
    @Environment(AuthService.self) private var auth

    var body: some View {
        Group {
            switch auth.state {
            case .unconfigured:
                FirebaseSetupView()
            case .loading:
                ZStack {
                    AnimatedBackground().ignoresSafeArea()
                    ProgressView().tint(.white)
                }
            case .signedOut:
                AuthView(auth: auth)
                    .transition(.opacity)
            case .signedIn:
                GameView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: auth.state)
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
        .environment(AuthService(repository: nil))
}
