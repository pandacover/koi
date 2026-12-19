import Foundation

public struct Pond: Scene {
    public init() {}

    public var hint: String {
        "Click water to feed, drag for ripples, tap pads to bloom. Five meals invite a golden koi."
    }

    private struct Koi {
        var nose: V
        var angle: Double
        var size: Double
        var speed = 38.0
        var beat = 0.0
        var turn = 0.0

        var direction: V { V(cos(angle), sin(angle)) }
    }

    private struct Ring {
        let point: V
        var age = 0.0
    }

    private struct Pad {
        let point: V
        let radius: Double
        let cut: Double

        init(_ x: Double, _ y: Double, _ radius: Double, _ cut: Double) {
            point = V(x, y)
            self.radius = radius
            self.cut = cut
        }

        func center(_ t: Double) -> V {
            point + V(3 * sin(t * 0.48 + cut), 2 * cos(t * 0.65 + cut))
        }
    }

    private static let pads = [
        Pad(65, 374, 80, -0.3), Pad(148, 217, 105, 0.8), Pad(301, 172, 65, 2.6),
        Pad(288, 320, 94, -0.65), Pad(432, 245, 41, 1.9), Pad(182, 427, 39, -1.4),
        Pad(1387, 890, 112, 3.0), Pad(1534, 765, 78, -2.0), Pad(1360, 691, 84, 2.0),
        Pad(1213, 817, 58, -1.8), Pad(1503, 590, 46, 0.3), Pad(1124, 907, 34, -0.4),
        Pad(66, 891, 59, 2.5), Pad(210, 948, 88, -0.9), Pad(285, 839, 48, 0.8)
    ]

    private var fish = [
        Koi(nose: V(876, 424), angle: -0.62, size: 1.34),
        Koi(nose: V(963, 620), angle: 2.25, size: 1.04, beat: 2),
        Koi(nose: V(552, 578), angle: -1.91, size: 0.91, beat: 4),
        Koi(nose: V(1200, 316), angle: 2.70, size: 0.74, beat: 1),
        Koi(nose: V(683, 813), angle: 0.12, size: 0.64, beat: 3)
    ]
    private var food: [V] = []
    private var rings: [Ring] = []
    private var lastDrag: V?

    private mutating func ripple(_ point: V) {
        if rings.count >= 12 { rings.removeFirst() }
        rings.append(Ring(point: point))
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        switch e.kind {
        case .down:
            lastDrag = e.point
            ripple(e.point)
            for i in Self.pads.indices.reversed() {
                let pad = Self.pads[i]
                let offset = e.point - pad.center(f.t)
                if V(offset.x, offset.y / 0.84).length < pad.radius {
                    let key = "lily-\(i)"
                    if s.values[key] == nil { s.values[key] = f.now }
                    return
                }
            }
            if food.count >= 10 { food.removeFirst() }
            food.append(e.point)
        case .drag:
            if let from = lastDrag, e.point.distance(to: from) >= 44 {
                ripple(e.point)
                lastDrag = e.point
            }
        case .up, .hover:
            lastDrag = nil
        }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        for i in rings.indices { rings[i].age += dt }
        rings.removeAll { $0.age > 2.4 }
        if fish.count == 5 && (s.values["meals", default: 0] >= 5 || s.focus > 0) {
            fish.append(Koi(nose: V(1450, 445), angle: 3.3, size: 1.22))
            ripple(fish[5].nose)
        }

        // Each morsel calls the nearest free koi. The others continue to forage.
        var targets: [Int: V] = [:]
        for point in food where targets.count < fish.count {
            let nearest = fish.indices.filter { targets[$0] == nil }.min {
                fish[$0].nose.distance(to: point) < fish[$1].nose.distance(to: point)
            }
            if let nearest { targets[nearest] = point }
        }
        for i in fish.indices {
            var k = fish[i]
            let phase = Double(i) * 4.18 + f.t * 0.53
            var speed = 37 + 10 * cos(phase) + 7 * cos(phase * 2.4)
            var goal = k.angle + 0.42 * sin(phase) + 0.24 * cos(phase * 0.63)
            if let target = targets[i] {
                let delta = target - k.nose
                goal = atan2(delta.y, delta.x)
                speed = min(176, 52 + delta.length * 0.6)
            } else {
                var steer = V(cos(goal), sin(goal))
                let ahead = k.nose + k.direction * 90
                let bounds = V(min(1350, max(250, ahead.x)), min(800, max(200, ahead.y)))
                steer = steer + (bounds - ahead) * 0.023
                for j in fish.indices where j != i {
                    let other = fish[j]
                    let gap = k.nose - (other.nose - other.direction * (75 * other.size))
                    if gap.length < 160 {
                        steer = steer + gap * ((160 - gap.length) * 0.00015)
                    }
                }
                goal = atan2(steer.y, steer.x)
            }
            let error = atan2(sin(goal - k.angle), cos(goal - k.angle))
            let limit = targets[i] == nil ? 0.93 : 2.9
            let turning = min(limit, max(-limit, error * 2.8))
            k.angle += turning * dt
            k.turn += (turning - k.turn) * min(1, 4 * dt)
            speed *= max(0.08, cos(error))
            k.speed += (speed - k.speed) * min(1, dt * 4.5)
            k.beat += (2.3 + k.speed * 0.029) * dt
            k.nose = k.nose + k.direction * (k.speed * dt)
            fish[i] = k
            if let bite = food.firstIndex(where: { $0.distance(to: k.nose) < 22 }) {
                ripple(food.remove(at: bite))
                s.values["meals", default: 0] += 1
            }
        }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let n = f.night
        p.gradient(mix(0x20545c, 0x0c1d35, n), mix(0x74b9ac, 0x275469, n))
        water(p, f)
        for (i, k) in fish.enumerated() { koi(p, k, i, n) }
        for point in food {
            p.oval(point.x, point.y + 3, 9, 6, 0x152e30, 0.28)
            p.oval(point.x, point.y, 7, 5.5, 0xe79a51)
            p.oval(point.x - 1, point.y - 2, 4, 2, 0xffefab)
        }
        for ring in rings {
            let t = ring.age / 2.4
            let r = 8 + 184 * t * (1.55 - 0.55 * t)
            for j in 0..<2 {
                let start = t + Double(j) * .pi
                let arc = (0...18).map { i -> V in
                    let a = start + Double(i) * 0.146
                    return ring.point + V(cos(a) * r, sin(a) * r * 0.76)
                }
                p.line(arc, 2.6, 0xeaffec, 0.64 * (1 - t))
                p.line(arc.map { $0 + V(0, 4) }, 3, 0x1a4552, 0.26 * (1 - t))
            }
        }
        for (i, pad) in Self.pads.enumerated() {
            let c = pad.center(f.t)
            leaf(p, c, pad, n)
            let wild = i == 3 || i == 8 || i == 14
            let reward = [4, 9, 1, 6, 12, 10].prefix(max(0, s.focus)).contains(i)
            if wild || reward || s.values["lily-\(i)"] != nil {
                let age = f.now - (s.values["lily-\(i)"] ?? (f.now - 10))
                let growth = wild || reward ? 1 : min(1, max(0.12, age / 4))
                let scale = min(1, pad.radius / 82) * growth
                flower(p, c + V(-8, -9), scale, reward || i == 8, n)
            }
        }
        reeds(p, f)
    }

    private func water(_ p: Painter, _ f: Frame) {
        let t = f.t
        // Broad bands of skylight, broken by the rippling surface.
        for i in 0..<7 {
            let a = Double(i)
            let x = 865 + a * 95 + 20 * sin(t * 0.21 + a)
            let w = 46 + 35 * sin(a * 3.7)
            p.poly([V(x, 0), V(x + w, 0), V(x - 476 + w, 1000), V(x - 620, 1000)],
                   0xb9ffe3, 0.034)
        }
        for i in 0..<74 {
            let a = Double(i)
            let x = 800 + 785 * sin(a * 8.25) + 14 * sin(t * 0.42 + a)
            let y = 500 + 494 * cos(a * 5.23) + 6 * cos(t * 0.57 + a)
            let width = 10 + 62 * (1 + sin(a * 2.73))
            let shimmer = 0.5 + 0.5 * cos(t * 0.79 + a)
            p.oval(x, y, width, 2 + 6 * shimmer, 0xc8fff4, 0.024 + 0.055 * shimmer)
            if i % 3 == 0 { p.oval(x, y - 4, width * 0.39, 1.4, 0xe6fff3, 0.24 * shimmer) }
        }
        for i in 0..<36 {
            let a = Double(i)
            let x = 800 + 740 * sin(a * 3.73) + 26 * sin(t * 0.21 + a)
            let y = 500 + 431 * cos(a * 2.1) + 15 * cos(t * 0.28 + a)
            let glow = pow(0.5 + 0.5 * cos(t * 1.3 + a), 3)
            p.oval(x, y, 2.4, 2.1, 0xffefad, 0.16 + 0.68 * glow)
            if glow > 0.45 { p.oval(x, y, 8, 8, 0xffed98, glow * 0.14) }
        }
    }

    private func koi(_ p: Painter, _ k: Koi, _ index: Int, _ night: Double) {
        let axis = k.direction
        let side = V(-axis.y, axis.x)
        // The swimming wave travels from gills to tail. Turning bows the spine.
        func at(_ x: Double, _ y: Double) -> V {
            let fraction = x / 200
            let wave = sin(k.beat - x * 0.026) * 35 + k.turn * 17
            let offset = y + wave * fraction * fraction
            return k.nose + (side * offset - axis * x) * k.size
        }
        let gold = index == 5
        let base: [UInt32] = [0xfff2d6, 0x293d44, 0xffa457, 0xd5ebe5, 0xffedc8, 0xffc549]
        let marking: [UInt32] = [0xe55536, 0xf6dbc0, 0xcc482a, 0x536e76, 0xde5430, 0xfff6ab]
        let shade = gold ? night * 0.16 : night * 0.45
        let body = mix(base[index], 0x326385, shade)
        let patch = mix(marking[index], 0x284e65, shade)
        let fin = mix(body, 0xfff7db, 0.4)
        let outline = [
            at(0, 0), at(3, -10), at(12, -18), at(27, -25), at(47, -28),
            at(65, -28), at(86, -25), at(114, -18), at(146, -10), at(165, -7),
            at(165, 7), at(146, 10), at(114, 18), at(86, 25), at(65, 28),
            at(47, 28), at(27, 25), at(12, 18), at(3, 10)
        ]
        p.poly(outline.map { $0 + V(8, 19) }, 0x0e3242, 0.27)
        if gold {
            let center = at(74, 0)
            p.oval(center.x, center.y, 134, 114, 0xffce50, 0.075)
            p.line([at(4, 0), at(68, 0), at(142, 0)], 82, 0xffda6b, 0.12)
        }
        for d in [-1.0, 1.0] {
            let flick = 7 * sin(k.beat * 0.78 + d)
            let tip = at(81 + flick, 52 * d)
            p.poly([at(42, 21*d), at(53, 40*d), at(68, 50*d), tip,
                    at(84, 44*d), at(70, 21*d)], fin, 0.69)
            p.line([at(45, 23*d), at(58, 42*d), tip], 1.6, fin, 0.64)
            p.poly([at(93, 16*d), at(124, 32*d), at(131, 31*d), at(118, 10*d)], fin, 0.54)
            p.poly([at(152, 5*d), at(174, 12*d), at(198, 29*d), at(214, 32*d),
                    at(205, 15*d), at(191, 0), at(152, 0)], fin, 0.78)
            p.line([at(157, 4*d), at(181, 12*d), at(206, 27*d)], 2, fin, 0.7)
        }
        p.poly(outline, body)
        if index != 3 {
            p.poly([at(6, 0), at(14, -12), at(26, -17), at(39, -9), at(34, 1),
                    at(38, 12), at(24, 17), at(14, 11)], patch)
        }
        p.poly([at(48, -23), at(65, -28), at(79, -25), at(76, -15), at(88, -6),
                at(83, 7), at(68, 13), at(62, 4), at(56, 4)], patch)
        p.poly([at(89, 23), at(98, 6), at(110, 4), at(116, -7), at(129, 0),
                at(125, 15), at(109, 19)], index == 1 ? 0xea6b43 : patch)
        p.poly([at(139, -11), at(149, -9), at(156, 4), at(146, 7)], patch)
        p.line([at(41, -17), at(64, -22), at(87, -19), at(120, -11)], 4, 0xfff9e9, 0.33)
        p.line([at(69, 0), at(87, 2), at(111, 1), at(134, 0)], 5, fin, 0.52)
        for d in [-1.0, 1.0] {
            let eye = at(18, 18*d)
            p.oval(eye.x, eye.y, 3.4 * k.size, 3.4 * k.size, 0x172e3a)
            p.oval(eye.x - 0.8, eye.y - 1.1, 1.1, 1.1, 0xfffbd9)
            p.line([at(5, 10*d), at(0, 16*d), at(1, 22*d)], 1.1, fin, 0.8)
        }
    }

    private func leaf(_ p: Painter, _ c: V, _ pad: Pad, _ night: Double) {
        let r = pad.radius
        let green = mix(0x41795e, 0x95b966, 0.5 + 0.48 * sin(pad.cut * 5))
        let fill = mix(green, 0x103952, night * 0.76)
        let light = mix(fill, 0xe6f6a8, 0.44)
        func edge(_ i: Int) -> V {
            let a = pad.cut + 0.18 + Double(i) * 5.94 / 32
            let radius = r * (1 + 0.021 * sin(5*a) + 0.017 * cos(9*a))
            return c + V(radius * cos(a), radius * 0.84 * sin(a))
        }
        let shape = [c] + (0...32).map(edge)
        p.poly(shape.map { $0 + V(4, 13) }, 0x153b40, 0.37)
        p.poly(shape.map { $0 + V(0, 4) }, 0x214e43)
        p.poly(shape, fill)
        p.line(shape, 1.8, light, 0.68)
        for i in stride(from: 2, through: 32, by: 5) {
            p.line([c, c + (edge(i) - c) * 0.9], 1.6, light, 0.42)
        }
        let drop = c + V(0.46 * r, -0.21 * r)
        p.oval(drop.x, drop.y, 0.073 * r, 0.06 * r, 0xd6fff6, 0.36)
        p.oval(drop.x - 1, drop.y - 2, 0.036 * r, 0.02 * r, 0xe8fff2, 0.86)
    }

    private func flower(_ p: Painter, _ c: V, _ scale: Double, _ white: Bool, _ night: Double) {
        let blush = mix(white ? 0xafd5d5 : 0xf495a3, 0xb2a2cc, night * 0.55)
        p.oval(c.x, c.y + 7, 48 * scale, 29 * scale, 0x173332, 0.3)
        for i in 0..<16 {
            let a = Double(i) * .pi / 4 + (i < 8 ? 0 : 0.39)
            let axis = V(cos(a), sin(a) * 0.75)
            let side = V(-sin(a), cos(a) * 0.75)
            let length = (i < 8 ? 52.0 : 33.0) * scale
            let center = c + axis * (length * 0.51)
            let tip = c + axis * length
            let w = side * (length * 0.24)
            let petal = [c, center + w, tip - axis * (0.18 * length) + w * 0.52,
                         tip, tip - axis * (0.18 * length) - w * 0.52, center - w]
            let blend = (i < 8 ? 0.23 : 0.68) + 0.14 * sin(a)
            p.poly(petal, mix(blush, 0xfff7e9, blend))
        }
        p.oval(c.x, c.y, 13 * scale, 10 * scale, 0xffbd51)
        p.oval(c.x - 2, c.y - 2, 8 * scale, 6 * scale, 0xffea90)
    }

    private func reeds(_ p: Painter, _ f: Frame) {
        for i in 0..<24 {
            let a = Double(i)
            let d = i < 12 ? 1.0 : -1.0
            let root = d > 0 ? V(-18, 24 + 13 * a) : V(1620, 1010 - (a - 12) * 12)
            let angle = 0.51 + 0.8 * cos(a * 2.35) + 0.035 * sin(f.t * 0.71 + a)
            let length = d * (239 + 118 * cos(a * 2.78))
            let stem = V(cos(angle), sin(angle)) * length
            let normal = V(-sin(angle), cos(angle)) * d
            let middle = root + stem * 0.54 - normal * 30
            let tip = root + stem
            let blade = [root, middle - normal * 10, tip, middle + normal * 10]
            let color = mix(0x204f46, 0x92b766, 0.48 + 0.45 * sin(a * 2.8))
            p.poly(blade, mix(color, 0x142c43, f.night * 0.75))
            p.line([root, middle, tip], 1.4, 0xe1f5ae, 0.26)
        }
    }
}
