import Foundation

public struct Clouds: Scene {
    public init() {}

    public var hint: String {
        "Drag between islands to weave rainbows. Click to grow trees. Drag the sky to lead the flock."
    }

    private static let islands: [(center: V, radius: Double)] = [
        (V(790, 535), 192), (V(389, 341), 117), (V(1214, 379), 131),
        (V(340, 708), 140), (V(1263, 730), 121)
    ]
    // Long crossings pass through the windmill meadow.
    private static let paths = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 3), (2, 4)]
    private static let initial = [2, 0, 1, 0, 0]

    private var origin: Int?
    private var pointer: V?
    private var leading = false
    private var lastCall = -100.0
    private var call = V(800, 400)
    private var rustle: [Int: Double] = [:]
    private var weaving: [Int: Double] = [:]
    private var birds: [Bird] = []

    private struct Bird {
        var pos: V
        var velocity: V
    }

    private func center(_ i: Int, _ t: Double) -> V {
        let bob = sin(t * 0.47 + Double(i) * 2.3)
        return Self.islands[i].center + V(0, bob * (i == 0 ? 4 : 9))
    }

    private func stage(_ i: Int, _ s: ProgressState) -> Int {
        let value = s.values["tree\(i)"] ?? Double(Self.initial[i])
        return Int(min(3, max(0, value)))
    }

    private func root(_ i: Int, _ t: Double) -> V {
        center(i, t) + V(i == 0 ? -68 : (i % 2 == 0 ? 14 : -14), -5)
    }

    private func hit(_ point: V, _ t: Double, _ s: ProgressState) -> Int? {
        for i in Self.islands.indices {
            let r = Self.islands[i].radius
            let d = point - center(i, t)
            if V(d.x, (d.y - 0.17 * r) * 1.8).length < r + 12 { return i }
            let tree = point - root(i, t)
            let h = r * (0.23 + 0.27 * Double(stage(i, s)))
            if abs(tree.x) < 0.6 * h && tree.y > -h && tree.y < 0 { return i }
            if i == 0 && abs(d.x - 63) < 60 && d.y > -175 && d.y < 0 { return i }
        }
        return nil
    }

    private func route(_ a: Int, _ b: Int) -> [Int] {
        if let edge = Self.paths.firstIndex(where: { ($0.0 == a && $0.1 == b) || ($0.0 == b && $0.1 == a) }) {
            return [edge]
        }
        return [a - 1, b - 1]
    }

    private mutating func grow(_ i: Int, _ t: Double, _ s: inout ProgressState) {
        s.values["tree\(i)"] = Double(min(3, stage(i, s) + 1))
        rustle[i] = t
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        guard f.playing else { return }
        pointer = e.point
        switch e.kind {
        case .down:
            origin = hit(e.point, f.t, s)
            leading = origin == nil
        case .up:
            if let a = origin, let b = hit(e.point, f.t, s) {
                if a == b {
                    grow(a, f.t, &s)
                } else {
                    var touched = Set<Int>()
                    for edge in route(a, b) where s.values["arc\(edge)"] != 1 {
                        s.values["arc\(edge)"] = 1
                        weaving[edge] = f.t
                        let (u, v) = Self.paths[edge]
                        touched.insert(u)
                        touched.insert(v)
                    }
                    for i in touched { grow(i, f.t, &s) }
                    rustle[b] = f.t
                }
            }
            origin = nil
        case .drag, .hover:
            break
        }
        if leading {
            call = e.point
            lastCall = f.t
            if e.kind == .up { leading = false }
        }
    }

    // A quadratic arch for each span, shared by the trails and flying birds.
    private func arc(_ edge: Int, _ u: Double, _ t: Double) -> V {
        let (i, j) = Self.paths[edge]
        let side = j % 2 == 0 ? 1.0 : -1.0
        let flank = i != 0
        let a = center(i, t) + V(side * Self.islands[i].radius * (flank ? 0.65 : 0.72), 0)
        let b = center(j, t) + V(side * Self.islands[j].radius * (flank ? 0.65 : -0.66), 0)
        let lift = flank ? V(side * 108, -43) : V(side * 16, -96)
        return a + (b - a) * u + lift * (4 * u * (1 - u))
    }

    private func destination(_ index: Int, _ homes: [Int], _ spans: [Int], _ t: Double) -> V {
        let k = Double(index)
        let phase = k * 2.4 + t * (0.63 + 0.04 * Double(index % 5))
        if leading || t - lastCall < 1.6 {
            let radius = 30 + 15 * sqrt(k)
            return call + V(radius * cos(phase * 1.7), radius * 0.66 * sin(phase * 1.7))
        }
        if !spans.isEmpty && index % 3 == 1 {
            let edge = spans[(index / 3) % spans.count]
            let u = 0.5 + 0.53 * sin(t * 0.51 + k * 0.72)
            return arc(edge, u, t) + V(0, -37 + 16 * cos(phase * 2))
        }
        let home = homes[index % homes.count]
        let r = Self.islands[home].radius
        let orbit = V(r * 0.93 * cos(phase), r * (0.35 * sin(phase * 2) - 0.79))
        return center(home, t) + orbit + V(0, 21 * cos(k * 7))
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if !f.playing {
            origin = nil
            leading = false
            pointer = nil
        }
        let spans = Self.paths.indices.filter { s.values["arc\($0)"] == 1 }
        var homes = [0, 0]
        for i in Self.islands.indices {
            homes += Array(repeating: i, count: stage(i, s))
        }
        let count = homes.count + spans.count + min(3, max(0, s.focus))
        if birds.count > count { birds.removeLast(birds.count - count) }
        let firstFrame = birds.isEmpty
        for i in birds.count..<count {
            let goal = destination(i, homes, spans, f.t)
            let pos = firstFrame ? goal : center(homes[i % homes.count], f.t) - V(0, 40)
            birds.append(Bird(pos: pos, velocity: V(35, -42)))
        }

        let flock = birds
        for (i, bird) in flock.enumerated() {
            let goal = destination(i, homes, spans, f.t)
            var desired = (goal - bird.pos) * 3.6
            for (j, other) in flock.enumerated() where i != j {
                let gap = bird.pos - other.pos
                let d = gap.length
                if d < 26 {
                    desired = desired + gap * ((26 - d) * 10 / max(1, d))
                } else if d < 80 {
                    desired = desired + (other.velocity - bird.velocity) * 0.12
                }
            }
            if let cursor = pointer, !leading && f.t - lastCall > 1.6 {
                let away = bird.pos - cursor
                if away.length < 105 {
                    desired = desired + away * (7 * (105 - away.length) / max(1, away.length))
                }
            }
            for (island, start) in rustle where f.t - start < 0.65 {
                let away = bird.pos - center(island, f.t)
                if away.length < 215 { desired = desired + V(away.x, -190) * 2.3 }
            }
            let speed = leading || f.t - lastCall < 1.6 ? 480.0 : 235.0
            desired = desired * min(1, speed / max(1, desired.length))
            let v = bird.velocity + (desired - bird.velocity) * (1 - exp(-5 * dt))
            birds[i] = Bird(pos: bird.pos + v * dt, velocity: v)
        }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        sky(p, f)
        for edge in Self.paths.indices where s.values["arc\(edge)"] == 1 {
            let age = f.t - (weaving[edge] ?? -100)
            rainbow(p, edge, f, min(1, age * 1.8), 0.82)
        }
        if f.playing, let a = origin, let end = pointer {
            if let b = hit(end, f.t, s), a != b {
                for edge in route(a, b) { rainbow(p, edge, f, 1, 0.45) }
            } else {
                let start = center(a, f.t)
                let trail = (0...24).map { k -> V in
                    let u = Double(k) / 24
                    return start + (end - start) * u - V(0, u * (1 - u) * min(360, start.distance(to: end)))
                }
                p.line(trail, 6, 0xffefbc, 0.55)
                p.line(trail, 2, 0xffffff)
            }
        }
        for i in [1, 2, 0, 3, 4] {
            meadow(p, i, f)
            if i == 0 { mill(p, center(i, f.t) + V(64, 1), f) }
            tree(p, i, f, stage(i, s))
        }
        bank(p, 966, 113, mix(0xfff7e6, 0x8087ae, f.night), f.t * 0.14)
        for (i, bird) in birds.enumerated() {
            swift(p, bird, Double(i), i < min(3, s.focus), f)
        }
    }

    private func bank(_ p: Painter, _ y: Double, _ r: Double, _ color: UInt32, _ phase: Double) {
        p.rect(0, y, 1600, 1001 - y, color)
        for j in -1...15 {
            let k = Double(j)
            let x = k * 120 + 43 * sin(phase + k * 0.6)
            let h = r * (0.77 + 0.3 * sin(k * 2.4 + y)) + 12 * cos(phase + k)
            p.oval(x, y, 148, h + 6, 0xfff6e2, 0.25)
            p.oval(x, y, 148, h, color)
        }
    }

    private func sky(_ p: Painter, _ f: Frame) {
        let n = f.night
        p.gradient(mix(0x78bada, 0x182747, n), mix(0xffe5bf, 0xa389ae, n))
        if n > 0 {
            for i in 0..<44 {
                let k = Double(i)
                let x = Double((347 * i + 89) % 1600)
                let y = Double((i * i * 31 + i * 111) % 492)
                p.oval(x, y, 1.4, 1.4, 0xfff9eb, n * (0.62 + 0.3 * sin(k + f.t)))
            }
        }
        let light = mix(0xfff3cd, 0xe7faff, n)
        for radius in [170.0, 115, 83, 66] {
            p.oval(1030, 211, radius, radius, light, 0.105)
        }
        p.oval(1030, 211, 55, 55, light)
        let haze = mix(0xfffcf0, 0xb4bfeb, n)
        for j in 0..<10 {
            let k = Double(j)
            let x = Double((j * 463 + 108) % 1600) + 64 * sin(f.t * 0.06 + k)
            let y = 204 + Double((j * 137) % 472)
            let w = 82 + 30 * cos(k)
            p.oval(x, y, w * 1.7, 6, haze, 0.26)
            p.oval(x - 18, y - 6, w * 0.72, 15, haze, 0.24)
            p.oval(x + 16, y - 15, w * 0.43, 22, haze, 0.28)
            p.oval(x + 64, y + 16, w * 0.67, 2, haze, 0.46)
        }
        bank(p, 747, 182, mix(0xf4eadd, 0x585e89, n), f.t * 0.05)
        bank(p, 855, 151, mix(0xf8d9c4, 0x6e729d, n), f.t * 0.09)
    }

    private func rainbow(_ p: Painter, _ edge: Int, _ f: Frame, _ progress: Double, _ opacity: Double) {
        let colors: [UInt32] = [0xf79d8d, 0xffdc94, 0xfff6d4, 0x93e2ce, 0x97b5ef]
        let path = (0...36).map { arc(edge, Double($0) / 36 * progress, f.t) }
        p.line(path, 29, 0xfff6d7, 0.18)
        for (j, color) in colors.enumerated() {
            let d = Double(j - 2) * 4
            let offset = edge < 4 ? V(0, d) : V(edge == 4 ? d : -d, 0)
            p.line(path.map { $0 + offset }, 4.6, color, opacity * (1 - 0.3 * f.night))
        }
        for j in 0..<3 {
            let u = (f.t * 0.14 + Double(j) / 3).truncatingRemainder(dividingBy: 1)
            let q = arc(edge, u * progress, f.t)
            p.oval(q.x, q.y, 3, 3, 0xffffff, sin(u * .pi))
        }
    }

    private func meadow(_ p: Painter, _ i: Int, _ f: Frame) {
        let c = center(i, f.t)
        let r = Self.islands[i].radius
        let n = f.night
        func pt(_ x: Double, _ y: Double) -> V { c + V(x * r, y * r) }
        let tip = pt(0.11 * cos(Double(i)), 0.9)
        let rock = mix(0x69667b, 0x2b3152, n)
        p.poly([pt(-1,0), pt(1,0), pt(0.71,0.45), pt(0.38,0.53), tip,
                pt(-0.26,0.69), pt(-0.65,0.55)], rock)
        p.poly([pt(-1,0), pt(-0.41,0.1), pt(-0.26,0.69), pt(-0.65,0.55)], 0x273956, 0.4)
        p.poly([pt(-0.41,0.1), pt(0.15,0.04), tip, pt(-0.26,0.69)], 0xb4acc2, 0.2)
        p.poly([pt(0.47,0.07), pt(1,0), pt(0.71,0.45), pt(0.38,0.53)], 0xffceab, 0.32 - n * 0.2)
        let moss = mix(0x388477, 0x225065, n)
        for j in 0..<12 {
            let k = Double(j + i * 5)
            let x = (Double(j) - 5.5) * 0.157
            let drop = 0.16 + 0.22 * abs(sin(k * 1.7))
            let end = pt(x, drop + 0.15)
            if j % 3 == 1 {
                let d = 4 * sin(f.t + k)
                p.line([pt(x, 0), end, end + V(d, 17)], 2.3, moss)
                p.oval(end.x + d, end.y + 18, 3, 5, 0xffdb91)
            }
            p.oval(c.x + x * r, c.y + 4, r * 0.113, r * drop, moss)
        }
        p.oval(c.x, c.y + 5, r, 0.2 * r, mix(0x78b47e, 0x38677a, n))
        p.oval(c.x, c.y, r, 0.185 * r, mix(0xffec9e, 0x86aca2, n))
        p.oval(c.x, c.y - 2, r * 0.986, 0.17 * r, mix(0xb7d57e, 0x518785, n))
        p.oval(c.x - r * 0.21, c.y, r * 0.65, r * 0.108, moss, 0.38)
        for j in 0..<12 {
            let k = Double(j + i * 13)
            let x = c.x + r * 0.85 * sin(3.75 * k)
            let y = c.y + r * 0.09 * cos(k * 6.9)
            p.oval(x, y, 2.9, 2.3, j % 3 == 0 ? 0xff9980 : 0xfff2c4, 0.9)
        }
        if i == 0 {
            let water = mix(0xa5ece5, 0x6bb8cc, n)
            let lip = pt(-0.17, 0.165)
            p.oval(lip.x, lip.y - 5, 39, 9, water)
            for j in 0..<9 {
                let k = Double(j)
                let start = lip + V((k - 4) * 6.4, -3)
                let h = 206 + 77 * sin(3.7 * k + f.t * 0.65)
                let drift = 15 + 8 * sin(k + f.t)
                p.poly([start - V(4,0), start + V(4,0), start + V(drift, h)], water, 0.86)
                let y = (k * 57 + f.t * 99).truncatingRemainder(dividingBy: h)
                p.oval(start.x + drift * y / h, start.y + y, 1.6, 8, 0xf1ffff, 0.76)
            }
        }
    }

    private func tree(_ p: Painter, _ i: Int, _ f: Frame, _ level: Int) {
        let base = root(i, f.t)
        let age = f.t - (rustle[i] ?? -100)
        let bounce = sin(age * 11) * exp(-5 * max(0, age))
        let h = Self.islands[i].radius * (0.23 + 0.27 * Double(level)) * (1 + bounce * 0.24)
        let sway = 0.03 * sin(f.t * 1.4 + Double(i)) + 0.12 * bounce
        func pt(_ x: Double, _ y: Double) -> V { base + V((x + sway * y) * h, -y * h) }
        let wood = mix(0x855555, 0x443757, f.night)
        p.oval(base.x - 8, base.y + 3, h * 0.25, h * 0.055, 0x244957, 0.26)
        if level == 0 {
            let bud = pt(0, 0.55)
            p.line([base, bud], 3, 0x44785a)
            p.oval(bud.x - 6, bud.y - 1, 8, 5, 0x5d9c67)
            p.oval(bud.x + 5, bud.y - 5, 6, 8, 0xffdc83)
            return
        }
        p.poly([pt(-0.07,0), pt(-0.018,0.3), pt(-0.09,0.74), pt(0,0.62),
                pt(0.05,0.29), pt(0.08,0)], wood)
        p.line([pt(0,0.27), pt(0.19,0.43), pt(0.25,0.63)], h * 0.038, wood)
        p.line([pt(0,0.34), pt(-0.21,0.43), pt(-0.28,0.58)], h * 0.033, wood)
        let colors: [UInt32] = [0xf29187, 0xf6bf67, 0x62b998, 0x88bd77, 0xfaac75]
        let leaf = mix(colors[i], 0x414478, f.night * 0.58)
        let shadow = mix(leaf, 0x443453, 0.32)
        let rim = mix(leaf, 0xffedbc, 0.45)
        let clusters = [V(-0.3,0.57), V(0.29,0.6), V(-0.15,0.77), V(0.12,0.82), V(0,0.61)]
        for (j, offset) in clusters.enumerated() {
            let q = pt(offset.x, offset.y)
            let w = h * (j == 4 ? 0.26 : 0.215)
            p.oval(q.x, q.y + 0.04 * h, w, w * 0.78, shadow)
            p.oval(q.x, q.y, w, w * 0.81, leaf)
            p.oval(q.x + w * 0.24, q.y - w * 0.42, w * 0.58, w * 0.32, rim, 0.73)
            if level == 3 {
                p.oval(q.x - w * 0.53, q.y + w * 0.18, 4, 4, 0xffefb0)
                p.oval(q.x - w * 0.29, q.y + w * 0.35, 2, 2, 0xfff5e1)
            }
        }
        if age >= 0 && age < 1.6 {
            for j in 0..<7 {
                let k = Double(j) * 2.4
                let petal = pt(cos(k) * (0.35 + age * 0.34), 0.7 + sin(k) * 0.23 - age * age * 0.17)
                p.oval(petal.x + age * 46, petal.y, 4, 2, 0xffedb9, 1 - age / 1.6)
            }
        }
    }

    private func mill(_ p: Painter, _ base: V, _ f: Frame) {
        func pt(_ x: Double, _ y: Double) -> V { base + V(x, y) }
        let plaster = mix(0xffebc7, 0xaab4cc, f.night)
        let timber = mix(0x874b43, 0x422f51, f.night)
        let hub = pt(0, -95)
        p.oval(base.x - 14, base.y + 3, 55, 9, 0x385460, 0.34)
        p.poly([pt(-37,0), pt(-24,-92), pt(24,-92), pt(37,0)], plaster)
        p.poly([pt(-37,0), pt(-24,-92), pt(-6,-92), pt(-14,0)], timber, 0.25)
        p.poly([pt(-36,-87), pt(0,-128), pt(36,-87)], mix(0xd96855, 0x8e4560, f.night))
        p.poly([pt(-36,-87), pt(0,-128), pt(-9,-87)], timber, 0.46)
        p.line([pt(-36,-87), pt(36,-87)], 4, timber)
        p.rect(base.x - 9, base.y - 19, 18, 20, timber)
        p.oval(base.x, base.y - 19, 9, 9, timber)
        p.oval(base.x, base.y - 55, 10, 10, timber)
        p.oval(base.x, base.y - 55, 7, 7, 0xffdc86)
        p.oval(base.x, base.y - 55, 23, 23, 0xffca71, f.night * 0.3)
        for j in 0..<4 {
            let a = Double(j) * .pi / 2 + f.t * 0.39 + 0.65
            let dir = V(cos(a), sin(a))
            let side = V(-dir.y, dir.x)
            let start = hub + dir * 23
            let end = hub + dir * 81
            p.poly([start, end, end + side * 16, start + side * 7], mix(0xfff8dc, 0xd4daef, f.night))
            p.line([hub, end], 3, timber)
            p.line([end, end + side * 16], 3, 0xd6745b)
        }
        p.oval(hub.x, hub.y, 8, 8, timber)
        p.oval(hub.x, hub.y, 4, 4, 0xffcb72)
    }

    private func swift(_ p: Painter, _ bird: Bird, _ index: Double, _ golden: Bool, _ f: Frame) {
        let scale = golden ? 1.19 : 0.86 + 0.12 * cos(index)
        let side = bird.velocity.x < 0 ? -scale : scale
        let tilt = min(0.6, max(-0.6, bird.velocity.y / 240))
        func pt(_ x: Double, _ y: Double) -> V {
            bird.pos + V(side * (x - y * tilt), scale * (y + x * tilt))
        }
        let ink: UInt32 = golden ? 0xffbc4c : mix(0x314963, 0xf5e8d9, f.night)
        let beat = sin(f.t * 10 + index * 4.7)
        let tip = -4 + 9 * beat
        if golden {
            p.oval(bird.pos.x, bird.pos.y, 20, 20, 0xffdc83, 0.25)
            p.line([pt(-5,0), pt(-15,2), pt(-23,beat * 3)], 1.8, 0xffe086)
        }
        p.poly([pt(0,1), pt(-6,tip * 0.82), pt(3,-3), pt(7,-3), pt(11,-1),
                pt(5,0), pt(1,3), pt(-5,2), pt(-12,5), pt(-8,0), pt(-12,-3)], ink)
        p.poly([pt(3,0), pt(-3,tip * 0.77), pt(-14,tip), pt(-6,tip * 0.35), pt(-3,2)],
               golden ? 0xffed97 : mix(0x466485, 0xbcc9ef, f.night))
    }
}
