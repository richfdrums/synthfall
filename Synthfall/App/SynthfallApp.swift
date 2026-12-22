import SwiftUI

@main
struct SynthfallApp: App {
    @State private var session = GameSession()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
                .onChange(of: phase) { _, now in
                    if now == .active { session.wake() } else { session.sleep() }
                }
        }
    }
}
