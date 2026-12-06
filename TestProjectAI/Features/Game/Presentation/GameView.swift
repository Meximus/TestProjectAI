import SwiftUI

struct GameView: View {
    @State private var engine = GameEngine()
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AuthService.self) private var auth
    @State private var showAccount = false
    @State private var signOutError: String?

    // Touch-drag bookkeeping.
    @State private var dragX = 0
    @State private var dragY = 0
    @State private var dragAxis: Axis?

    var body: some View {
        ZStack {
            AnimatedBackground().ignoresSafeArea()

            VStack(spacing: 12) {
                header
                HStack(alignment: .top, spacing: 10) {
                    leftColumn.frame(width: 78)
                    board
                    nextColumn.frame(width: 78)
                }
                #if os(iOS)
                controls
                #endif
            }
            .padding(14)
            .blur(radius: engine.phase == .playing ? 0 : 6)
            .animation(.easeInOut(duration: 0.3), value: engine.phase)

            overlay
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { engine.pauseIfPlaying() }
        }
        .sensoryFeedback(.selection, trigger: engine.moveEvent)
        .sensoryFeedback(.impact(weight: .light), trigger: engine.lockEvent)
        .sensoryFeedback(.impact(weight: .heavy), trigger: engine.hardDropEvent)
        .sensoryFeedback(.success, trigger: engine.clearEvent)
        .sensoryFeedback(.error, trigger: engine.gameOverEvent)
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 640)
        #endif
    }

    // MARK: Layout

    private var header: some View {
        HStack(spacing: 10) {
            stat("SCORE", engine.score)
            stat("LEVEL", engine.level)
            stat("LINES", engine.lines)
            Button {
                engine.togglePause()
            } label: {
                Image(systemName: engine.phase == .paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial.opacity(0.55), in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .disabled(engine.phase != .playing && engine.phase != .paused)
            accountButton
        }
    }

    private var accountButton: some View {
        Button {
            engine.pauseIfPlaying()
            showAccount = true
        } label: {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 18, weight: .bold))
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial.opacity(0.55), in: Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel("Account")
        .onChange(of: showAccount) { _, shown in
            // Give keyboard input back to the game after the dialog closes.
            if !shown { focused = true }
        }
        .confirmationDialog(accountTitle, isPresented: $showAccount, titleVisibility: .visible) {
            Button("Log out", role: .destructive) {
                do {
                    try auth.signOut()
                } catch {
                    signOutError = AuthErrorMessage.text(for: error)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Couldn't log out", isPresented: Binding(get: { signOutError != nil }, set: { if !$0 { signOutError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(signOutError ?? "")
        }
    }

    private var accountTitle: String {
        guard case .signedIn(let user) = auth.state else { return "Account" }
        if let email = user.email, email != user.name { return "Signed in as \(user.name)\n\(email)" }
        return "Signed in as \(user.name)"
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        GlassCard(title: title) {
            Text(value, format: .number)
                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(value)))
                .animation(.spring(duration: 0.35), value: value)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }

    private var leftColumn: some View {
        VStack(spacing: 10) {
            GlassCard(title: "HOLD") {
                PiecePreview(kind: engine.held, dimmed: !engine.canHold)
                    .frame(height: 44)
                    .id(engine.held)
                    .transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity),
                                            removal: .opacity))
            }
            .animation(.spring(duration: 0.35, bounce: 0.45), value: engine.held)
            GlassCard(title: "BEST") {
                Text(engine.highScore, format: .number)
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
    }

    private var nextColumn: some View {
        GlassCard(title: "NEXT") {
            VStack(spacing: 4) {
                ForEach(Array(engine.queue.prefix(4).enumerated()), id: \.element.id) { index, item in
                    PiecePreview(kind: item.kind)
                        .frame(height: index == 0 ? 46 : 34)
                        .opacity(index == 0 ? 1 : 0.65)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .scale(scale: 1.4).combined(with: .opacity)))
                }
            }
            .animation(.spring(duration: 0.4, bounce: 0.3), value: engine.queue)
        }
    }

    private var board: some View {
        BoardView(engine: engine)
            .overlay {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(dragGesture(cell: geo.size.width / CGFloat(GameEngine.cols)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Overlays

    @ViewBuilder private var overlay: some View {
        switch engine.phase {
        case .ready:
            overlayCard {
                PrismTitle(size: 42)
                Text("Stack the falling prisms.\nFill rows to shatter them.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.75))
                playButton("Play")
                controlsHelp
            }
        case .paused:
            overlayCard {
                Text("Paused")
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                playButton("Resume") { engine.togglePause() }
            }
        case .over:
            overlayCard {
                Text("GAME OVER")
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.pink, .orange], startPoint: .leading, endPoint: .trailing))
                Text(engine.score, format: .number)
                    .font(.system(size: 54, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                if engine.score > 0 && engine.score >= engine.highScore {
                    Text("★ New best ★")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                        .phaseAnimator([1.0, 1.15]) { v, s in v.scaleEffect(s) }
                } else {
                    Text("Best \(engine.highScore)")
                        .foregroundStyle(.white.opacity(0.7))
                }
                playButton("Play again")
            }
            .transition(.scale(scale: 0.7).combined(with: .opacity).animation(.spring(duration: 0.5, bounce: 0.4).delay(0.9)))
        case .playing:
            EmptyView()
        }
    }

    private func overlayCard<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 18, content: content)
            .padding(28)
            .frame(maxWidth: 360)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.pink, .purple, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: 1.5))
            .shadow(color: .purple.opacity(0.5), radius: 30)
            .padding(24)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    private func playButton(_ title: String, action: (() -> Void)? = nil) -> some View {
        Button {
            if let action { action() } else { engine.start() }
            focused = true
        } label: {
            Text(title)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .padding(.horizontal, 36)
                .padding(.vertical, 14)
                .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing),
                            in: Capsule())
                .shadow(color: .pink.opacity(0.6), radius: 12)
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }

    private var controlsHelp: some View {
        #if os(iOS)
        Text("Drag to move · Tap to rotate\nFlick down to drop · Flick up to hold")
            .font(.footnote)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white.opacity(0.55))
        #else
        Text("← → move · ↑ / X rotate · Z rotate back\n↓ soft drop · Space drop · C hold · P pause")
            .font(.footnote)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white.opacity(0.55))
        #endif
    }

    // MARK: Input

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let chars = press.characters.lowercased()
        if engine.phase != .playing {
            if press.key == .return || press.key == .space || chars == "p" {
                if engine.phase == .paused { engine.togglePause() } else if press.key != .space || engine.phase != .over { engine.start() }
                return .handled
            }
            return .ignored
        }
        switch press.key {
        case .leftArrow: engine.moveLeft()
        case .rightArrow: engine.moveRight()
        case .downArrow: engine.softDrop()
        case .upArrow: engine.rotate()
        case .space: if press.phase == .down { engine.hardDrop() }
        case .escape: engine.togglePause()
        default:
            switch chars {
            case "x": engine.rotate()
            case "z": engine.rotate(clockwise: false)
            case "c": engine.hold()
            case "p": engine.togglePause()
            default: return .ignored
            }
        }
        return .handled
    }

    private func dragGesture(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard engine.phase == .playing else { return }
                let tx = v.translation.width, ty = v.translation.height
                if dragAxis == nil, max(abs(tx), abs(ty)) > 12 {
                    dragAxis = abs(tx) > abs(ty) ? .horizontal : .vertical
                }
                switch dragAxis {
                case .horizontal:
                    let target = Int((tx / (cell * 0.9)).rounded(.towardZero))
                    while dragX < target { engine.moveRight(); dragX += 1 }
                    while dragX > target { engine.moveLeft(); dragX -= 1 }
                case .vertical:
                    let target = max(0, Int(ty / cell))
                    while dragY < target { engine.softDrop(); dragY += 1 }
                case nil:
                    break
                }
            }
            .onEnded { v in
                defer { dragX = 0; dragY = 0; dragAxis = nil }
                guard engine.phase == .playing else { return }
                let tx = v.translation.width, ty = v.translation.height
                let flick = v.predictedEndTranslation.height - ty
                if dragAxis == nil && abs(tx) < 12 && abs(ty) < 12 {
                    engine.rotate(clockwise: v.location.x >= cell * CGFloat(GameEngine.cols) / 3)
                } else if dragAxis == .vertical && flick > cell * 4 {
                    engine.hardDrop()
                } else if dragAxis == .vertical && ty < -cell * 1.5 {
                    engine.hold()
                }
            }
    }

    #if os(iOS)
    private var controls: some View {
        HStack(spacing: 10) {
            ControlButton(symbol: "tray.and.arrow.down.fill") { engine.hold() }
            ControlButton(symbol: "arrow.left", repeats: true) { engine.moveLeft() }
            ControlButton(symbol: "arrow.clockwise", big: true) { engine.rotate() }
            ControlButton(symbol: "arrow.right", repeats: true) { engine.moveRight() }
            ControlButton(symbol: "arrow.down", repeats: true) { engine.softDrop() }
            ControlButton(symbol: "arrow.down.to.line") { engine.hardDrop() }
        }
        .opacity(engine.phase == .playing ? 1 : 0.4)
    }
    #endif
}

#if os(iOS)
/// A circular glass button that can auto-repeat while held.
private struct ControlButton: View {
    let symbol: String
    var big = false
    var repeats = false
    let action: () -> Void

    @State private var pressed = false
    @State private var repeatTask: Task<Void, Never>?

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: big ? 22 : 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: big ? 62 : 50, height: big ? 62 : 50)
            .background(.ultraThinMaterial.opacity(pressed ? 0.9 : 0.55), in: Circle())
            .overlay(Circle().strokeBorder(
                LinearGradient(colors: [.pink.opacity(0.8), .cyan.opacity(0.8)], startPoint: .top, endPoint: .bottom),
                lineWidth: pressed ? 2 : 1))
            .shadow(color: .cyan.opacity(pressed ? 0.7 : 0), radius: 10)
            .scaleEffect(pressed ? 0.88 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.5), value: pressed)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    action()
                    guard repeats else { return }
                    repeatTask = Task {
                        try? await Task.sleep(for: .milliseconds(180))
                        while !Task.isCancelled {
                            action()
                            try? await Task.sleep(for: .milliseconds(50))
                        }
                    }
                }
                .onEnded { _ in
                    pressed = false
                    repeatTask?.cancel()
                    repeatTask = nil
                })
    }
}
#endif

#Preview {
    GameView()
        .environment(AuthService(repository: nil))
}
