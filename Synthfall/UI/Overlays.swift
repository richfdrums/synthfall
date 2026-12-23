import SwiftUI

struct PauseView: View {
    let session: GameSession
    @Binding var sheet: RootView.Sheet?

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            GlassCard {
                Text("PAUSED").font(.wide(26, .black).italic()).foregroundStyle(.white)
                Button("RESUME") { session.resume() }.buttonStyle(NeonButton(filled: true))
                Button("RESTART") { session.start(session.mode) }.buttonStyle(NeonButton(color: .neonCyan))
                Button("QUIT") { session.quit() }.buttonStyle(NeonButton())
                HStack(spacing: 14) {
                    Button("How to play") { sheet = .help }
                    Button("Settings") { sheet = .settings }
                }
                .font(.system(size: 15, weight: .semibold))
                .buttonStyle(QuietButton())
                NowPlaying(session: session)
            }
        }
    }
}

struct GameOverView: View {
    let session: GameSession

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            GlassCard {
                Text("END OF THE ROAD")
                    .font(.wide(21, .black).italic())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(session.score.formatted())
                    .font(.wide(46, .black).monospacedDigit())
                    .foregroundStyle(LinearGradient(colors: [.neonGold, .neonPink], startPoint: .top, endPoint: .bottom))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                Text(session.isNewBest ? "New best" : "Best \(session.settings.best(session.mode).formatted())")
                    .font(.system(size: 16, weight: .semibold).monospacedDigit())
                    .foregroundStyle(session.isNewBest ? Color.neonCyan : .white.opacity(0.85))
                Text("Level \(session.level)  ·  \(session.lines) lines")
                    .font(.system(size: 15).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.bottom, 8)
                Button("DRIVE AGAIN") { session.start(session.mode) }.buttonStyle(NeonButton(filled: true))
                Button("MENU") { session.quit() }.buttonStyle(NeonButton(color: .neonCyan))
            }
            .foregroundStyle(.white)
        }
    }
}

struct SettingsView: View {
    let session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var settings = session.settings
        NavigationStack {
            Form {
                Section("Sound") {
                    LabeledContent("Music") { Slider(value: $settings.music, in: 0...1).accessibilityLabel("Music volume") }
                    LabeledContent("Effects") { Slider(value: $settings.effects, in: 0...1).accessibilityLabel("Effects volume") }
                }
                Section {
                    Toggle("Haptics", isOn: $settings.haptics)
                    Toggle("Calm visuals", isOn: $settings.calm)
                } footer: {
                    Text("Calm visuals removes screen flashes and shake, and softens the pulsing.")
                }
                CreditsSection(titles: session.soundtrack.map(\.title))
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onChange(of: [settings.music, settings.effects]) { session.applySettings() }
            .onChange(of: [settings.haptics, settings.calm]) { session.applySettings() }
        }
        .tint(.neonPink)
        .preferredColorScheme(.dark)
    }
}

/// The attribution that the soundtrack's license requires. Keep it in step with the README.
struct CreditsSection: View {
    var titles: [String]

    var body: some View {
        Section {
            ForEach(titles, id: \.self) { Text($0) }
            Link("nihilore.com", destination: URL(string: "https://www.nihilore.com")!)
            Link("License: CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
        } header: {
            Text("Music by Nihilore")
        } footer: {
            Text("The tracks are unmodified.")
        }
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Touch") {
                    row("hand.draw", "Drag sideways", "Move")
                    row("hand.tap", "Tap right or left half", "Rotate that way")
                    row("arrow.down", "Drag down", "Fall faster")
                    row("arrow.down.to.line", "Flick down", "Drop")
                    row("arrow.up", "Flick up, or tap Hold", "Hold piece")
                }
                Section {
                    row("sun.horizon.fill", "Clear lines", "Charge the sun")
                    row("metronome.fill", "Drop on the beat", "Extra charge and points")
                    row("bolt.fill", "Full sun: tap Overdrive", "12 seconds of glory")
                } header: {
                    Text("Overdrive")
                } footer: {
                    Text("In Overdrive, pieces fall slowly, points double, and every clear also vaporizes your lowest unfinished row. A two-finger tap triggers it too.")
                }
                Section("Keyboard") {
                    row("arrow.left.arrow.right", "← →  or  A D", "Move")
                    row("arrow.clockwise", "↑  or  X   /   Z", "Rotate right / left")
                    row("arrow.down.to.line", "Space   /   ↓", "Drop / fall faster")
                    row("square.on.square", "C   /   Return", "Hold / Overdrive")
                    row("pause.fill", "Esc  or  P", "Pause")
                }
                Section {
                    Text("Classic has one preview and no hold, ghost, wall kicks or Overdrive.")
                    Text("Game controllers work too.")
                }
            }
            .navigationTitle("How to play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Got it") { dismiss() } }
        }
        .tint(.neonPink)
        .preferredColorScheme(.dark)
    }

    private func row(_ icon: String, _ action: String, _ result: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(Color.neonPink).frame(width: 30)
            Text(action)
            Spacer(minLength: 12)
            Text(result).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 15))
        .accessibilityElement(children: .combine)
    }
}
