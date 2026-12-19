import XCTest
import Worlds

final class StudioTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testAmbientInputAndFocusAcrossSceneChange() throws {
        let studio = Studio(Journal(), now: now)
        let tap = Touch(.down, V(500, 540))
        studio.input(tap)
        XCTAssertTrue(studio.state.items.isEmpty)
        studio.setPlaying(true)
        studio.input(tap)
        studio.setPlaying(false)
        XCTAssertEqual(studio.state.items.count, 1)
        studio.start(minutes: 5, now: now)
        studio.select(.clouds)
        studio.start(minutes: 25, now: now)
        XCTAssertEqual(studio.focusWorld, .island)
        XCTAssertEqual(studio.settle(now.addingTimeInterval(300)), .island)
        XCTAssertEqual(studio.state.focus, 0)
        let data = try JSONEncoder().encode(studio.snapshot())
        let restored = Studio(try JSONDecoder().decode(Journal.self, from: data), now: now)
        XCTAssertEqual(restored.world, .clouds)
        restored.select(.island)
        XCTAssertEqual(restored.state.focus, 1)
        XCTAssertEqual(restored.state.items.count, 1)
        XCTAssertNil(restored.deadline)
    }

    func testSlowFrameResumeAndOverdueFocus() {
        let studio = Studio(Journal(), now: now)
        studio.start(minutes: 5, now: now)
        let later = now.addingTimeInterval(7 * 86400)
        studio.advance(7 * 86400, now: later)
        XCTAssertEqual(studio.frame.now, later.timeIntervalSince1970)
        XCTAssertEqual(studio.frame.t, 0.25, accuracy: 0.001)
        let restored = Studio(studio.snapshot(), now: later)
        XCTAssertEqual(restored.state.focus, 1)
        XCTAssertNil(restored.settle(later))
        restored.start(minutes: 5, now: later)
        restored.cancel(now: later)
        XCTAssertNil(restored.deadline)
    }

    func testPointerMatchesArtworkOnRetinaAndCroppedScreens() {
        for size in [V(1512, 982), V(2560, 1600), V(1920, 1080), V(1024, 768)] {
            let view = Viewport(width: size.x, height: size.y)
            let pond = V(896, 578)
            XCTAssertLessThan(view.worldPoint(pond * view.scale + view.origin).distance(to: pond), 1e-6)
            XCTAssertLessThan(view.worldPoint(size * 0.5).distance(to: V(800, 500)), 1e-6)
            XCTAssertEqual(view.worldPoint(V(-10000, 10000)), V(0, 1000))
        }
    }

    func testAudioProducesStereoWithinRange() {
        for id in WorldID.allCases {
            for weather in Weather.allCases {
                let sound = Soundscape(world: id, weather: weather)
                var different = false
                var peak = 0.0
                for _ in 0..<4096 {
                    let sample = sound.sample()
                    guard sample.x.isFinite && sample.y.isFinite else { return XCTFail(id.title) }
                    peak = max(peak, abs(sample.x), abs(sample.y))
                    if sample.x != sample.y { different = true }
                }
                XCTAssertTrue(different, id.title)
                XCTAssertTrue((0.001...1).contains(peak), id.title)
            }
        }
    }
}
