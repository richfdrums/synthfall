import SwiftUI

struct HUDView: View {
    let session: GameSession

    var body: some View {
        let l = session.layout
        ZStack(alignment: .topLeading) {
            if session.mode == .outrun { label("HOLD", in: l.hold) }
            label("NEXT", in: l.next)
            stats(l)
            footer(l)
            popups(l)
            if session.countdown > 0, session.screen == .playing {
                Text("\(session.countdown)")
                    .font(.wide(110, .black).italic())
                    .foregroundStyle(.white)
                    .shadow(color: .neonPink, radius: 24)
                    .id(session.countdown)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
                    .animation(.easeOut(duration: 0.25), value: session.countdown)
                    .position(x: l.board.midX, y: l.board.midY)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func label(_ s: String, in r: CGRect) -> some View {
        Text(s)
            .font(.wide(10, .semibold))
            .foregroundStyle(.white.opacity(0.8))
            .position(x: r.midX, y: r.minY + 13)
            .allowsHitTesting(false)
    }

    @ViewBuilder private func stats(_ l: GameLayout) -> some View {
        Group {
            if l.isWide {
                VStack(alignment: .leading, spacing: 20) {
                    stat("SCORE", session.score.formatted(), 28)
                    stat("LEVEL", "\(session.level)", 28)
                    stat("LINES", "\(session.lines)", 28)
                    stat("BEST", max(session.score, session.settings.best(session.mode)).formatted(), 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                VStack(spacing: 3) {
                    Text(session.score.formatted())
                        .font(.wide(24, .heavy).monospacedDigit())
                        .contentTransition(.numericText(value: Double(session.score)))
                        .minimumScaleFactor(0.45)
                        .lineLimit(1)
                    Text("LEVEL \(session.level)").font(.wide(12)).foregroundStyle(Color.neonGold)
                    Text("\(session.lines) lines").font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.8), radius: 5)
        .frame(width: l.stats.width, height: l.stats.height)
        .position(x: l.stats.midX, y: l.stats.midY)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ name: String, _ value: String, _ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.wide(11, .semibold)).foregroundStyle(.white.opacity(0.75))
            Text(value).font(.wide(size, .heavy).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.4)
        }
    }

    @ViewBuilder private func footer(_ l: GameLayout) -> some View {
        Button { session.pause() } label: {
            Image(systemName: "pause.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 44, height: 44)
                .background(Circle().fill(.black.opacity(0.4)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pause")
        .position(l.pause)

        if session.overdriveReady {
            Button { session.triggerOverdrive() } label: {
                Text("OVERDRIVE")
                    .font(.wide(15, .black).italic())
                    .foregroundStyle(Color(red: 0.1, green: 0, blue: 0.12))
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .background(Capsule().fill(LinearGradient(colors: [.neonGold, .neonPink], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: .neonPink, radius: 16)
            }
            .buttonStyle(.plain)
            .transition(.scale.combined(with: .opacity))
            .position(x: l.footer.midX, y: l.footer.midY)
        } else if session.isOverdrive {
            Text("OVERDRIVE  ×2")
                .font(.wide(15, .black).italic())
                .foregroundStyle(Color.neonGold)
                .shadow(color: .neonPink, radius: 10)
                .position(x: l.footer.midX, y: l.footer.midY)
                .allowsHitTesting(false)
        }
    }

    private func popups(_ l: GameLayout) -> some View {
        VStack(spacing: 10) {
            ForEach(session.popups) { p in
                VStack(spacing: 2) {
                    Text(p.title)
                        .font(.wide(p.big ? 38 : 22, .black).italic())
                        .foregroundStyle(.white)
                        .shadow(color: p.color, radius: 3)
                        .shadow(color: p.color, radius: 14)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                    if let d = p.detail {
                        Text(d).font(.system(size: p.big ? 17 : 14, weight: .bold).monospacedDigit())
                            .foregroundStyle(p.color)
                            .shadow(color: .black, radius: 3)
                    }
                }
                .transition(.asymmetric(insertion: .scale(scale: 1.7).combined(with: .opacity),
                                        removal: .offset(y: -34).combined(with: .opacity)))
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0.35), value: session.popups)
        .frame(width: l.board.width - 12)
        .position(x: l.board.midX, y: l.board.minY + l.board.height * 0.27)
        .allowsHitTesting(false)
    }
}
