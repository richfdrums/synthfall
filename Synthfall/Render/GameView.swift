import MetalKit
import SwiftUI

/// Hosts the Metal scene and forwards touches that no SwiftUI control claimed.
struct GameView: UIViewRepresentable {
    let session: GameSession

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var renderer: Renderer? }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.session = session
        view.preferredFramesPerSecond = 120
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Game board"
        view.accessibilityTraits = .allowsDirectInteraction
        let renderer = Renderer(view: view, session: session)
        context.coordinator.renderer = renderer
        view.delegate = renderer
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {}

    final class TouchView: MTKView {
        weak var session: GameSession?
        private var finger: UITouch?

        /// Only the playfield, so the buttons around it stay reachable with VoiceOver.
        override var accessibilityFrame: CGRect {
            get { UIAccessibility.convertToScreenCoordinates(session?.layout.board ?? bounds, in: self) }
            set {}
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            if (event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 1) >= 2 {
                finger = nil
                session?.touchCancelled()
                session?.triggerOverdrive()
                return
            }
            guard let t = touches.first else { return }
            finger = t
            session?.touchBegan(t.location(in: self))
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let finger, touches.contains(finger) else { return }
            session?.touchMoved(finger.location(in: self))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let finger, touches.contains(finger) else { return }
            session?.touchEnded(finger.location(in: self))
            self.finger = nil
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            finger = nil
            session?.touchCancelled()
        }
    }
}
