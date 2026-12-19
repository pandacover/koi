import Foundation

public struct V: Codable, Equatable {
    public var x, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }

    public static func + (l: V, r: V) -> V { V(l.x + r.x, l.y + r.y) }
    public static func - (l: V, r: V) -> V { V(l.x - r.x, l.y - r.y) }
    public static func * (v: V, k: Double) -> V { V(v.x * k, v.y * k) }
    public var length: Double { hypot(x, y) }
    public func distance(to other: V) -> Double { (self - other).length }
}

public struct Item: Codable, Equatable {
    public var kind: String
    public var point: V
    public var born, value: Double

    public init(_ kind: String, _ point: V, _ born: Double, _ value: Double = 0) {
        self.kind = kind
        self.point = point
        self.born = born
        self.value = value
    }
}

public struct ProgressState: Codable, Equatable {
    public var focus = 0
    public var values: [String: Double] = [:]
    public var items: [Item] = []
    public init() {}
}

public enum Weather: String, Codable, CaseIterable {
    case clear, rain, snow, mist
}

public struct Frame {
    public var t, now, night: Double
    public var playing: Bool
    public var weather: Weather

    public init(t: Double, now: Double, night: Double, playing: Bool, weather: Weather) {
        self.t = t
        self.now = now
        self.night = night
        self.playing = playing
        self.weather = weather
    }
}

public struct Touch {
    public enum Kind { case down, drag, up, hover }
    public let kind: Kind
    public let point: V

    public init(_ kind: Kind, _ point: V) {
        self.kind = kind
        self.point = point
    }
}

public protocol Painter: AnyObject {
    func gradient(_ top: UInt32, _ bottom: UInt32)
    func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ color: UInt32, _ opacity: Double)
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ opacity: Double)
    func poly(_ points: [V], _ color: UInt32, _ opacity: Double)
    func line(_ points: [V], _ width: Double, _ color: UInt32, _ opacity: Double)
}

public extension Painter {
    func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ color: UInt32) {
        oval(cx, cy, rx, ry, color, 1)
    }
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32) {
        rect(x, y, w, h, color, 1)
    }
    func poly(_ points: [V], _ color: UInt32) { poly(points, color, 1) }
    func line(_ points: [V], _ width: Double, _ color: UInt32) { line(points, width, color, 1) }
}

public func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
    let k = min(1, max(0, amount))
    func component(_ shift: Int) -> UInt32 {
        let x = Double((a >> shift) & 255)
        let y = Double((b >> shift) & 255)
        return UInt32((x + (y - x) * k).rounded()) << shift
    }
    return component(16) | component(8) | component(0)
}

public protocol Scene {
    init()
    var hint: String { get }
    mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState)
    mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState)
    func draw(_ p: Painter, _ f: Frame, _ s: ProgressState)
}

public enum WorldID: String, CaseIterable, Codable {
    case island, pond, window, railway, garden, planes, village, ocean, clouds, sand, universe

    public var title: String {
        switch self {
        case .island: return "Little Island"
        case .pond: return "Koi Pond"
        case .window: return "Rainy Window"
        case .railway: return "Tiny Railway"
        case .garden: return "Moon Garden"
        case .planes: return "Paper Planes"
        case .village: return "Snowy Village"
        case .ocean: return "Deep Ocean"
        case .clouds: return "Cloud Islands"
        case .sand: return "Zen Sand"
        case .universe: return "Little Universe"
        }
    }

    public func scene() -> any Scene {
        switch self {
        case .island: return Island()
        case .pond: return Pond()
        case .window: return RainWindow()
        case .railway: return Railway()
        case .garden: return Garden()
        case .planes: return Planes()
        case .village: return Village()
        case .ocean: return Ocean()
        case .clouds: return Clouds()
        case .sand: return Sand()
        case .universe: return Universe()
        }
    }
}
