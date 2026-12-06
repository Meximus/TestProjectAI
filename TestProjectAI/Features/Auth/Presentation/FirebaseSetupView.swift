import SwiftUI

/// Shown instead of crashing when `GoogleService-Info.plist` isn't bundled.
struct FirebaseSetupView: View {
    var body: some View {
        ZStack {
            AnimatedBackground().ignoresSafeArea()
            VStack(spacing: 16) {
                PrismTitle(size: 36)
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.orange)
                Text("Firebase isn't configured")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text("Add GoogleService-Info.plist to the TestProjectAI/Resources folder and rebuild. See the README for the steps.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(28)
            .frame(maxWidth: 380)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(24)
        }
    }
}
