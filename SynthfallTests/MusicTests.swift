import AVFoundation
import XCTest
@testable import Synthfall

final class MusicTests: XCTestCase {
    /// The ambient categories are muted by the silent switch.
    func testSoundIgnoresTheSilentSwitch() {
        withExtendedLifetime(GameSession()) {
            XCTAssertEqual(AVAudioSession.sharedInstance().category, .playback)
        }
    }

    func testEveryTrackIsBundledAnalyzedAndPlayable() {
        let m = MusicPlayer()
        m.volume = 0
        XCTAssertFalse(m.tracks.isEmpty)
        for t in m.tracks {
            XCTAssertGreaterThan(t.beats.count, 100, t.file)
            XCTAssertFalse(t.envelope.isEmpty, t.file)
            XCTAssertEqual(t.artist, "Nihilore", "\(t.file): credit other artists in CreditsSection too")
        }
        // One full rotation plays everything once.
        var heard: Set<String> = []
        for _ in m.tracks { m.skip(fade: 0); heard.insert(m.current?.file ?? "") }
        XCTAssertEqual(heard, Set(m.tracks.map(\.file)))
        m.suspend()
    }

    func testOpeningTrackVaries() {
        let openers = (0..<24).map { _ -> String in
            let m = MusicPlayer()
            m.volume = 0
            m.skip(fade: 0)
            m.suspend()
            return m.current?.title ?? "none"
        }
        print("OPENERS", Dictionary(grouping: openers) { $0 }.mapValues(\.count))
        XCTAssertGreaterThan(Set(openers).count, 1)
    }

    func testBeatLookup() {
        var t = Track(unanalyzed: "My+Song.mp3")
        XCTAssertEqual(t.title, "My Song")
        XCTAssertNil(t.beatIndex(at: 1))
        t.beats = [1, 2, 3]
        XCTAssertNil(t.beatIndex(at: 0.5))
        XCTAssertEqual(t.beatIndex(at: 1), 0)
        XCTAssertEqual(t.beatIndex(at: 2.9), 1)
        XCTAssertEqual(t.beatIndex(at: 99), 2)
    }
}
