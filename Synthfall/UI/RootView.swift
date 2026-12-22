import SwiftUI

struct RootView: View {
    let session: GameSession
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable { case help, settings; var id: String { rawValue } }

    var body: some View {
        GeometryReader { geo in
            let full = CGSize(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                              height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
            ZStack {
                GameView(session: session)
                    .accessibilityHidden(session.screen != .playing)
                if session.screen == .menu {
                    MenuView(session: session, sheet: $sheet)
                        .padding(geo.safeAreaInsets)
                        .transition(.opacity)
                } else {
                    HUDView(session: session)
                    if session.screen == .paused {
                        PauseView(session: session, sheet: $sheet).transition(.opacity)
                    }
                    if session.screen == .over {
                        GameOverView(session: session).transition(.opacity.animation(.easeIn(duration: 0.5).delay(0.9)))
                    }
                }
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.3), value: session.screen)
            .onChange(of: full, initial: true) { session.setView(size: full, safe: geo.safeAreaInsets) }
            .onChange(of: geo.safeAreaInsets) { session.setView(size: full, safe: geo.safeAreaInsets) }
        }
        .background(Color("LaunchBackground").ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sheet(item: $sheet) { which in
            switch which {
            case .help: HelpView()
            case .settings: SettingsView(session: session)
            }
        }
    }
}
