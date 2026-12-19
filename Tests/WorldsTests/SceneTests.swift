import Foundation
import XCTest
import Worlds

final class SceneTests: XCTestCase {
    private let start = Frame(t: 2, now: 1_800_000_000, night: 0, playing: false, weather: .clear)

    func testEverySceneRedrawsDeterministically() {
        for id in WorldID.allCases {
            var scene = id.scene()
            var state = ProgressState()
            var frame = start
            checkDrawing(id, scene, frame, state)
            advance(&scene, &frame, &state)
            frame.playing = true

            for (index, weather) in Weather.allCases.enumerated() {
                frame.weather = weather
                frame.night = Double(index) / Double(max(1, Weather.allCases.count - 1))
                state.focus += 1
                let point = V(320 + 280 * Double(index), 560)
                scene.input(Touch(.hover, point), frame, &state)
                scene.input(Touch(.down, point), frame, &state)
                scene.input(Touch(.up, point), frame, &state)
                advance(&scene, &frame, &state)
                checkDrawing(id, scene, frame, state)

                scene.input(Touch(.down, V(800, 500)), frame, &state)
                for step in 1...12 {
                    let target = V(800, 500) + (point - V(800, 500)) * (Double(step) / 12)
                    scene.input(Touch(.drag, target), frame, &state)
                    advance(&scene, &frame, &state)
                }
                checkDrawing(id, scene, frame, state)
                scene.input(Touch(.up, point), frame, &state)
            }

            frame.playing = false
            for _ in 0..<60 { advance(&scene, &frame, &state) }
            checkDrawing(id, scene, frame, state)
        }
    }

    func testProgressRoundTripsAndStaysSmallAfterExtendedPlay() {
        for id in WorldID.allCases {
            var scene = id.scene()
            var frame = start
            frame.playing = true
            var state = ProgressState()
            state.focus = 8

            for i in 0..<256 {
                let point = V(200 + 80 * Double(i % 16), 200 + 40 * Double(i / 16))
                scene.input(Touch(.down, point), frame, &state)
                scene.input(Touch(.up, point), frame, &state)
                advance(&scene, &frame, &state)
            }

            // A single uninterrupted stroke must also fit in the per-world save.
            var point = V(200, 800)
            scene.input(Touch(.down, point), frame, &state)
            for i in 1...2048 {
                point.x = 1400 - 20 * Double(abs(i % 120 - 60))
                scene.input(Touch(.drag, point), frame, &state)
                advance(&scene, &frame, &state)
            }
            scene.input(Touch(.up, point), frame, &state)

            do {
                let data = try JSONEncoder().encode(state)
                XCTAssertLessThanOrEqual(data.count, 128 * 1024, id.title)
                var restored = try JSONDecoder().decode(ProgressState.self, from: data)
                XCTAssertTrue(restored == state, "\(id.title) progress changed during JSON round trip")
                var resumed = id.scene()
                frame.playing = false
                advance(&resumed, &frame, &restored)
                checkDrawing(id, resumed, frame, restored)
            } catch {
                XCTFail("\(id.title) progress could not be saved or loaded: \(error)")
            }
        }
    }

    private func advance(_ scene: inout any Scene, _ frame: inout Frame, _ state: inout ProgressState) {
        let dt = 1.0 / 30
        frame.t += dt
        frame.now += dt
        scene.step(dt, frame, &state)
    }

    private func checkDrawing(_ id: WorldID, _ scene: any Scene, _ frame: Frame, _ state: ProgressState) {
        let context = "\(id.title) at t=\(frame.t), \(frame.weather), playing=\(frame.playing)"
        let first = ScenePainter()
        let second = ScenePainter()
        scene.draw(first, frame, state)
        scene.draw(second, frame, state)
        XCTAssertGreaterThan(first.commands.count, 1, context)
        if let i = first.commands.firstIndex(where: { !$0.isFinite }) {
            XCTFail("\(context) drew non-finite values in command \(i)")
            return
        }
        XCTAssertTrue(first.commands == second.commands, "\(context) changed on redraw")
    }
}

private final class ScenePainter: Painter {
    enum Command: Equatable {
        case gradient(UInt32, UInt32)
        case oval(Double, Double, Double, Double, UInt32, Double)
        case rect(Double, Double, Double, Double, UInt32, Double)
        case poly([V], UInt32, Double)
        case line([V], Double, UInt32, Double)

        var isFinite: Bool {
            switch self {
            case .gradient:
                return true
            case let .oval(x, y, w, h, _, opacity), let .rect(x, y, w, h, _, opacity):
                return x.isFinite && y.isFinite && w.isFinite && h.isFinite && opacity.isFinite
            case let .poly(points, _, opacity):
                return opacity.isFinite && points.allSatisfy { $0.x.isFinite && $0.y.isFinite }
            case let .line(points, width, _, opacity):
                return width.isFinite && opacity.isFinite && points.allSatisfy { $0.x.isFinite && $0.y.isFinite }
            }
        }
    }

    private(set) var commands: [Command] = []

    func gradient(_ top: UInt32, _ bottom: UInt32) {
        commands.append(.gradient(top, bottom))
    }

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: UInt32, _ opacity: Double) {
        commands.append(.oval(x, y, rx, ry, color, opacity))
    }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ opacity: Double) {
        commands.append(.rect(x, y, w, h, color, opacity))
    }

    func poly(_ points: [V], _ color: UInt32, _ opacity: Double) {
        commands.append(.poly(points, color, opacity))
    }

    func line(_ points: [V], _ width: Double, _ color: UInt32, _ opacity: Double) {
        commands.append(.line(points, width, color, opacity))
    }
}
