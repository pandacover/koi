import Foundation
import XCTest
import Worlds

final class IslandTests: XCTestCase {
    private var scene = Island()
    private var state = ProgressState()
    private var frame = Frame(t: 0, now: 1_800_000_000, night: 0, playing: true, weather: .clear)
    private let grass = V(500, 540)
    private let pond = V(896, 578)

    private func tap(_ point: V) {
        scene.input(Touch(.down, point), frame, &state)
        scene.input(Touch(.up, point), frame, &state)
    }

    private func reopen(after seconds: Double) throws {
        let data = try JSONEncoder().encode(state)
        state = try JSONDecoder().decode(ProgressState.self, from: data)
        scene = Island()
        frame.t = 0
        frame.now += seconds
    }

    func testOrchardGrowsWhileAppIsClosed() throws {
        tap(grass)
        XCTAssertEqual(state.items, [Item("seed", grass, frame.now)])
        try reopen(after: 3 * 86400)
        tap(grass)
        XCTAssertTrue(state.items.isEmpty)
        XCTAssertEqual(state.values["harvests"], 1)
        tap(grass)
        XCTAssertEqual(state.items, [Item("seed", grass, frame.now)])
    }

    func testWateringShortensWaitAcrossRelaunch() throws {
        tap(grass)
        tap(grass)
        tap(grass)
        try reopen(after: 36 * 3600)
        tap(grass)
        XCTAssertEqual(state.values["harvests"], 1)
        XCTAssertTrue(state.items.isEmpty)
    }

    func testFishingAwardsOneCatchAfterBite() {
        tap(pond)
        for tick in 1...50 {
            frame.t = Double(tick) / 10
            scene.step(0.1, frame, &state)
            XCTAssertEqual(state.values["fish", default: 0], tick < 26 ? 0 : 1)
        }
        XCTAssertEqual(state.values["visits"], 1)
    }

    func testSkippingStoneAcrossBankDoesNotCast() {
        let bank = V(1200, 578)
        scene.input(Touch(.down, pond), frame, &state)
        scene.input(Touch(.drag, bank), frame, &state)
        scene.input(Touch(.up, bank), frame, &state)
        for tick in 1...30 {
            frame.t = Double(tick) / 10
            scene.step(0.1, frame, &state)
        }
        XCTAssertNil(state.values["fish"])
        XCTAssertEqual(state.values["visits"], 1)
    }

    func testGoingAmbientCancelsUnfinishedPondGesture() {
        scene.input(Touch(.down, pond), frame, &state)
        frame.playing = false
        scene.step(0.1, frame, &state)
        frame.playing = true
        scene.input(Touch(.up, V(960, 578)), frame, &state)
        XCTAssertEqual(state, ProgressState())
    }

    func testBridgeUnlocksAndLanternsPersist() throws {
        let left = V(231, 485)
        let right = V(1369, 462)
        tap(left)
        XCTAssertEqual(state, ProgressState())
        tap(grass)
        tap(left)
        tap(right)
        XCTAssertNil(state.values["bridge1"])
        try reopen(after: 60)
        XCTAssertEqual(state.values["bridge0"], 1)
        XCTAssertEqual(state.values["lamp0"], 1)
        tap(left)
        XCTAssertEqual(state.values["lamp0"], 0)
        state.focus = 1
        tap(right)
        XCTAssertEqual(state.values["bridge1"], 1)
        XCTAssertEqual(state.values["lamp1"], 1)
    }

    func testButterflyCooldownSurvivesRelaunch() throws {
        let wing = V(793, 501) // First butterfly at animation time zero.
        tap(wing)
        XCTAssertEqual(state.values["wings"], 1)
        try reopen(after: 15)
        tap(wing)
        XCTAssertEqual(state.values["wings"], 1)
        frame.now += 1
        tap(wing)
        XCTAssertEqual(state.values["wings"], 2)
    }
}
