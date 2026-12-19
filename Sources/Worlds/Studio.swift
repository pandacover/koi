import Foundation

/// Desktop windows mirror one simulation. The journal is synchronized on world
/// changes and snapshots, so a drag doesn't copy the entire save each frame.
public final class Studio {
    private var book: Journal
    private var scene: any Scene
    public private(set) var state: ProgressState
    public private(set) var frame: Frame
    public var world: WorldID { book.selected }
    public var hint: String { scene.hint }
    public var deadline: Date? { book.deadline }
    public var focusWorld: WorldID? { book.focusWorld }

    public init(_ journal: Journal, now: Date = Date()) {
        book = journal
        state = journal[journal.selected]
        scene = journal.selected.scene()
        frame = Frame(t: 0, now: now.timeIntervalSince1970, night: Atmosphere.night(at: now),
                      playing: false, weather: .clear)
        settle(now)
        scene.step(0, frame, &state)
    }

    public func progress(_ id: WorldID) -> ProgressState { id == world ? state : book[id] }

    public func snapshot() -> Journal {
        var result = book
        result[world] = state
        return result
    }

    public func select(_ id: WorldID) {
        guard id != world else { return }
        book[world] = state
        book.selected = id
        state = book[id]
        scene = id.scene()
        frame.t = 0
        scene.step(0, frame, &state)
    }

    public func setPlaying(_ playing: Bool) {
        frame.playing = playing
        scene.step(0, frame, &state)
    }

    public func setSky(night: Double, weather: Weather) {
        frame.night = night
        frame.weather = weather
    }

    public func input(_ event: Touch) {
        if frame.playing { scene.input(event, frame, &state) }
    }

    public func start(minutes: Int, now: Date) {
        settle(now)
        if deadline == nil { book.start(minutes: minutes, now: now) }
    }

    public func cancel(now: Date) {
        settle(now)
        book.cancel()
    }

    @discardableResult
    public func settle(_ now: Date) -> WorldID? {
        guard let due = deadline, now >= due else { return nil }
        book[world] = state
        let rewarded = book.finishIfDue(now: now)
        state = book[world]
        return rewarded
    }

    public func advance(_ elapsed: Double, now: Date) {
        frame.now = now.timeIntervalSince1970
        // Skip time spent asleep. Substep slow ambient frames for stable physics.
        let seconds = min(0.25, max(0, elapsed))
        let n = max(1, Int(ceil(seconds * 15)))
        let dt = seconds / Double(n)
        for _ in 0..<n {
            frame.t += dt
            scene.step(dt, frame, &state)
        }
    }

    public func draw(_ painter: Painter) {
        scene.draw(painter, frame, state)
        Atmosphere.draw(painter, frame)
    }
}

/// The centered cover transform and its inverse for pointer events.
public struct Viewport {
    public let scale: Double
    public let origin: V
    public init(width: Double, height: Double) {
        scale = max(0.001, max(width / 1600, height / 1000))
        origin = V((width - 1600 * scale) / 2, (height - 1000 * scale) / 2)
    }

    public func worldPoint(_ location: V) -> V {
        let point = (location - origin) * (1 / scale)
        return V(min(1600, max(0, point.x)), min(1000, max(0, point.y)))
    }
}
