import SwiftUI

struct MenuView: View {
    let session: GameSession
    @Binding var sheet: RootView.Sheet?
    @State private var modeAfterHelp: GameMode?

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20).frame(maxHeight: 90)
            ChromeText(text: "SYNTHFALL", size: 72)
                .padding(.horizontal, 22)
                .frame(maxWidth: 620)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 16)
            VStack(spacing: 14) {
                Button("DRIVE") { start(.outrun) }
                    .buttonStyle(NeonButton(filled: true))
                    .accessibilityHint("Modern rules with Overdrive")
                best(.outrun)
                Button("CLASSIC") { start(.classic) }
                    .buttonStyle(NeonButton(color: .neonCyan))
                    .accessibilityHint("Old-school rules")
                best(.classic)
                HStack(spacing: 14) {
                    Button("How to play") { sheet = .help }
                    Button("Settings") { sheet = .settings }
                }
                .font(.system(size: 16, weight: .semibold))
                .buttonStyle(QuietButton())
            }
            .frame(maxWidth: 320)
            .padding(.horizontal, 32)
            NowPlaying(session: session).padding(.top, 12).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: sheet) { _, now in
            if now == nil, let mode = modeAfterHelp {
                modeAfterHelp = nil
                session.start(mode)
            }
        }
    }

    /// The first game is preceded by the controls, since they are gestures.
    private func start(_ mode: GameMode) {
        guard session.settings.seenHelp else {
            session.settings.seenHelp = true
            modeAfterHelp = mode
            sheet = .help
            return
        }
        session.start(mode)
    }

    private func best(_ mode: GameMode) -> some View {
        let score = session.settings.best(mode)
        return Text(score > 0 ? "Best \(score.formatted())" : mode == .outrun ? "Modern rules, plus Overdrive" : "No hold, no ghost, no mercy")
            .font(.system(size: 14, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))
            .shadow(color: .black, radius: 4)
            .padding(.bottom, 6)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(.black.opacity(0.4)))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct NowPlaying: View {
    let session: GameSession
    var body: some View {
        Button { session.skipTrack() } label: {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                Text(session.trackArtist.isEmpty ? session.trackTitle : "\(session.trackTitle) — \(session.trackArtist)")
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "forward.fill").imageScale(.small)
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.8))
            .shadow(color: .black, radius: 3)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Now playing \(session.trackTitle). Skip track")
    }
}
