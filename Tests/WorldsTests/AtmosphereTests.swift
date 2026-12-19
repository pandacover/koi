import Foundation
import XCTest
import Worlds

final class AtmosphereTests: XCTestCase {
    private func night(_ hour: Int, _ minute: Int = 0, offset: Int = 0) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offset * 60)!
        let date = Date(timeIntervalSince1970: Double((hour * 60 + minute) * 60))
        return Atmosphere.night(at: date, calendar: calendar)
    }

    func testTwilightAndPlateaus() {
        XCTAssertEqual(night(0), 1)
        XCTAssertEqual(night(5), 1)
        XCTAssertEqual(night(6), 0.5)
        XCTAssertEqual(night(7), 0)
        XCTAssertEqual(night(12), 0)
        XCTAssertEqual(night(17), 0)
        XCTAssertEqual(night(18), 0.5)
        XCTAssertEqual(night(19), 1)
        XCTAssertEqual(night(23, 59), 1)
        for minute in 0..<120 {
            let dusk = night(17, minute)
            XCTAssertEqual(dusk, night(7, -minute), accuracy: 1e-10)
            let change = night(17, minute + 1) - dusk
            XCTAssertGreaterThan(change, 0)
            XCTAssertLessThan(change, 0.013)
        }
    }

    func testCalendarUsesLocalWallTimeAcrossMidnight() {
        XCTAssertEqual(night(0, 30, offset: 330), 0.5)
        XCTAssertEqual(night(0, 30, offset: -360), night(18, 30))
        XCTAssertEqual(night(21, 30, offset: 600), 0)
    }

    private func render(_ weather: Weather, at time: Double) -> [WeatherPainter.Mark] {
        let painter = WeatherPainter()
        let frame = Frame(t: time, now: 0, night: 0.5, playing: false, weather: weather)
        Atmosphere.draw(painter, frame)
        return painter.marks
    }

    func testClearDrawsNothing() {
        XCTAssertTrue(render(.clear, at: 0).isEmpty)
    }

    func testOverlaysAreTranslucentDeterministicAndAnimated() {
        for weather in [Weather.rain, .snow, .mist] {
            let marks = render(weather, at: 42)
            XCTAssertFalse(marks.isEmpty)
            XCTAssertTrue(marks.allSatisfy { $0.opacity > 0 && $0.opacity < 1 })
            XCTAssertNotEqual(marks, render(weather, at: 42.1))
            XCTAssertEqual(marks, render(weather, at: 42))
        }
    }
}

private final class WeatherPainter: Painter {
    struct Mark: Equatable {
        let points: [V]
        let size: V
        let color: UInt32
        let opacity: Double
    }

    var marks: [Mark] = []

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: UInt32, _ opacity: Double) {
        marks.append(Mark(points: [V(x, y)], size: V(rx, ry), color: color, opacity: opacity))
    }

    func line(_ points: [V], _ width: Double, _ color: UInt32, _ opacity: Double) {
        marks.append(Mark(points: points, size: V(width, width), color: color, opacity: opacity))
    }

    func gradient(_ top: UInt32, _ bottom: UInt32) { XCTFail("Weather replaced the background") }
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ opacity: Double) {
        XCTFail("Unexpected rectangle")
    }
    func poly(_ points: [V], _ color: UInt32, _ opacity: Double) { XCTFail("Unexpected polygon") }
}
