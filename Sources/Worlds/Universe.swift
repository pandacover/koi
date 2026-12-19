import Foundation

public struct Universe: Scene {
    public init() {}

    public var hint: String {
        "Click space to make a planet. Drag to change its orbit. Click a planet to reverse it."
    }

    private let sun = V(800, 510)
    private let tilt = -0.235
    private let squash = 0.49
    private let limit = 10
    private var held: Int?
    private var start = V(0, 0)
    private var dragged = false
    private var created = false
    private var hover: V?
    private var ripple: (point: V, time: Double)?

    private struct Surface {
        let name: String
        let shade, body, light, stripe: UInt32
        let size: Double
        let axis: Double
        var ringed: Bool { name == "opal" || name == "rose" }
    }

    private static let surfaces = [
        Surface(name: "opal", shade: 0x343560, body: 0x6cbac6, light: 0xffefcb, stripe: 0xc8fff1, size: 65, axis: -0.36),
        Surface(name: "clay", shade: 0x53294c, body: 0xdc6c56, light: 0xffde9d, stripe: 0xffb880, size: 43, axis: 0.24),
        Surface(name: "iris", shade: 0x342559, body: 0x9678cc, light: 0xffdccf, stripe: 0xe7b0ee, size: 32, axis: -0.12),
        Surface(name: "ice", shade: 0x1b345f, body: 0x4698d0, light: 0xdffff0, stripe: 0x89ffff, size: 20, axis: 0.38),
        Surface(name: "rose", shade: 0x482954, body: 0xc6618a, light: 0xffd7ae, stripe: 0xffabc7, size: 37, axis: 0.32),
        Surface(name: "honey", shade: 0x66374d, body: 0xdd9544, light: 0xffefb2, stripe: 0xffcc74, size: 27, axis: -0.43),
        Surface(name: "jade", shade: 0x203657, body: 0x319c95, light: 0xe9ffcb, stripe: 0x8ce4bf, size: 41, axis: 0.14)
    ]

    private func surface(_ body: Item) -> Surface {
        Self.surfaces.first { $0.name == body.kind } ?? Self.surfaces[0]
    }

    private func polar(_ angle: Double, _ radius: Double = 1) -> V {
        V(cos(angle) * radius, sin(angle) * radius)
    }

    private func rotate(_ point: V, _ angle: Double) -> V {
        let c = cos(angle), s = sin(angle)
        return V(point.x * c - point.y * s, point.x * s + point.y * c)
    }

    private func project(_ point: V) -> V {
        sun + rotate(V(point.x, point.y * squash), tilt)
    }

    private func orbit(_ point: V) -> V {
        let local = rotate(point - sun, -tilt)
        let angle = atan2(local.y / squash, local.x)
        let radius = V(local.x, local.y / squash).length
        return polar(angle, min(640, max(185, radius)))
    }

    private func initial() -> [Item] {
        let positions = [polar(2.62, 605), polar(5.97, 490), polar(1.12, 335), polar(4.23, 192)]
        return positions.enumerated().map { i, point in
            let style = Self.surfaces[i]
            return Item(style.name, point, 0, style.size)
        }
    }

    // Store the orbital vector at animation time zero, so only gestures write to progress.
    private func speed(_ planet: Item) -> Double {
        let rate = 0.043 * pow(335 / max(185, planet.point.length), 1.5)
        return planet.value < 0 ? -rate : rate
    }

    private func position(_ planet: Item, _ t: Double) -> V {
        rotate(planet.point, speed(planet) * t)
    }

    private func place(_ planet: inout Item, _ point: V, _ t: Double) {
        planet.point = point
        planet.point = rotate(point, -speed(planet) * t)
    }

    private func radius(_ planet: Item, _ point: V) -> Double {
        let size = min(abs(planet.value), point.length * 0.115)
        return size * (1 + point.y * 0.00026)
    }

    private func hit(_ target: V, _ items: [Item], _ t: Double) -> Int? {
        var front: Int?
        var depth = -Double.infinity
        for (i, planet) in items.enumerated() {
            let point = position(planet, t)
            if point.y > depth && target.distance(to: project(point)) <= radius(planet, point) + 9 {
                front = i
                depth = point.y
            }
        }
        return front
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        guard f.playing else { return }
        if s.items.isEmpty { s.items = initial() }
        hover = e.point
        switch e.kind {
        case .hover:
            break
        case .down:
            start = e.point
            dragged = false
            held = hit(start, s.items, f.t)
            created = held == nil
            if created {
                let styles = Self.surfaces
                let saved = s.values["next"] ?? 4
                let index = (0..<Double(styles.count)).contains(saved) ? Int(saved) : 4
                let style = styles[index]
                s.values["next"] = Double((index + 1) % styles.count)
                if s.items.count >= limit { s.items.removeFirst() }
                var planet = Item(style.name, V(0, 0), f.now, style.size)
                let point = orbit(start)
                place(&planet, point, f.t)
                s.items.append(planet)
                held = s.items.count - 1
                ripple = (project(point), f.t)
            }
        case .drag, .up:
            guard let i = held, s.items.indices.contains(i) else { return }
            if e.point.distance(to: start) > 5 { dragged = true }
            if dragged {
                place(&s.items[i], orbit(e.point), f.t)
            } else if e.kind == .up && !created {
                let point = position(s.items[i], f.t)
                s.items[i].value *= -1
                place(&s.items[i], point, f.t)
                ripple = (project(point), f.t)
            }
            if e.kind == .up { held = nil }
        }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if s.items.isEmpty { s.items = initial() }
        if s.items.count > limit { s.items.removeFirst(s.items.count - limit) }
        if !f.playing {
            held = nil
            hover = nil
        }
        if let event = ripple, f.t - event.time > 1.2 { ripple = nil }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let planets = s.items.isEmpty ? initial() : s.items
        let points = planets.map { position($0, f.t) }
        let order = points.indices.sorted { points[$0].y < points[$1].y }
        let selected = held ?? hover.flatMap { hit($0, planets, f.t) }

        sky(p, f)
        dust(p, f.t)
        for i in order {
            let point = points[i]
            let active = f.playing && selected == i
            let tint = surface(planets[i]).stripe
            let path = (0...112).map { project(polar(Double($0) * .pi / 56, point.length)) }
            p.line(path, active ? 1.7 : 1, tint, active ? 0.55 : 0.19)
            let direction = speed(planets[i]) > 0 ? -1.0 : 1.0
            for k in 0..<3 {
                let tail = (0...8).map { j in
                    project(rotate(point, direction * Double(k * 8 + j) * 0.028))
                }
                p.line(tail, 2.2 - 0.4 * Double(k), tint, 0.33 - 0.10 * Double(k))
            }
        }
        if let event = ripple {
            let age = max(0, (f.t - event.time) / 1.2)
            let ring = (0...48).map { event.point + polar(Double($0) * .pi / 24, 18 + 108 * age) }
            p.line(ring, 2, 0xffedce, max(0, 0.55 * (1 - age)))
        }

        let split = order.prefix { points[$0].y < 0 }
        for i in split { world(p, planets[i], points[i], i, f.t, s.focus) }
        star(p, f.t)
        for i in order.dropFirst(split.count) { world(p, planets[i], points[i], i, f.t, s.focus) }
    }

    private func sky(_ p: Painter, _ f: Frame) {
        p.gradient(mix(0x191b40, 0x070e24, f.night), mix(0x43305c, 0x221635, f.night))
        // Folded sheets of blue gas and rose dust, with a dark lane between them.
        for i in 0..<4 {
            let colors: [UInt32] = [0x5ca6cf, 0xa581df, 0xfc86a7, 0x100f31]
            let heights = [0.0, 113.0, 186.0, 80.0]
            var spine = [V]()
            for j in 0...64 {
                let x = Double(j) * 30 - 160
                let wave = sin(x * 0.006 + f.t * 0.014 + Double(i) * 0.64)
                let curl = cos(x * 0.016 - f.t * 0.013 + Double(i)) * 22
                spine.append(V(x, 750 - x * 0.42 + heights[i] + wave * 83 + curl))
            }
            for k in 1...12 {
                let scale = Double(k) / 12
                var top = [V](), bottom = [V]()
                for point in spine {
                    let bulge = 0.76 + 0.19 * sin(point.x * 0.009 + Double(i))
                    let width = (i == 3 ? 97.0 : 245.0) * scale * scale
                    let edge = width * (bulge + 0.09 * cos(point.x * 0.035 + scale * 4))
                    top.append(point - V(0, edge))
                    bottom.append(point + V(0, edge * 0.85))
                }
                p.poly(top + bottom.reversed(), colors[i], i == 3 ? 0.06 : 0.026)
            }
        }
        for i in 0..<159 {
            let n = Double(i)
            let x = (n * 679.3 + sin(n) * 76 + 97).truncatingRemainder(dividingBy: 1600)
            let y = (n * 417.7 + cos(4 * n) * 175 + 212).truncatingRemainder(dividingBy: 1000)
            let r = 1.05 + 0.64 * sin(18 * n)
            let a = 0.62 + 0.24 * sin(f.t * (0.45 + r * 0.24) + n)
            let color: UInt32 = i % 4 == 0 ? 0xffdbc1 : 0xd0edff
            if i % 17 == 0 {
                let h = 12 * a
                p.oval(x, y, 12, 12, color, a * 0.09)
                p.poly([V(x-h, y), V(x-1, y-1), V(x, y-h*1.5), V(x+1, y-1),
                        V(x+h, y), V(x+1, y+1), V(x, y+h*1.5), V(x-1, y+1)], color, a)
            }
            p.oval(x, y, r, r, color, a)
        }
    }

    private func dust(_ p: Painter, _ t: Double) {
        for i in 0..<57 {
            let n = Double(i)
            let d = 412 + 17 * sin(3.7 * n) + 10 * cos(n)
            let a = 2.4 * n + t * 0.032 + sin(n) * 0.21
            let pt = project(polar(a, d))
            let size = 1.4 + 1.1 * cos(n * 1.75)
            p.oval(pt.x, pt.y, size * 1.25, size, i % 3 == 0 ? 0xf7ced2 : 0xc1bbec, 0.5)
        }
    }

    private func star(_ p: Painter, _ t: Double) {
        let r = 67 + 1.3 * sin(0.8 * t)
        for i in (1...24).reversed() {
            let u = Double(i) / 24
            let h = r + 280 * u * u
            p.oval(sun.x, sun.y, h, h, 0xff8750, 0.095 - u * 0.084)
        }
        for i in 0..<9 {
            let a = Double(i) * 2.4 + 0.033 * t
            var flare = [V]()
            for j in 0...16 {
                let u = Double(j) / 16
                let h = (13 + 7 * cos(t * 0.5 + a * 4)) * sin(u * .pi)
                flare.append(sun + polar(a + u * 0.31, r - 4 + h))
            }
            p.line(flare, 2, 0xffcb76, 0.54)
        }
        for i in 0...16 {
            let u = Double(i) / 16
            let h = r * (1 - 0.55 * u)
            let color = mix(0xffac51, 0xfff9ce, 1 - pow(1 - u, 4))
            p.oval(sun.x - u * 11, sun.y - u * 14, h, h, color)
        }
        for i in 0..<14 {
            let a = Double(i) * 2.4 - t * 0.05
            let q = sun + polar(a, r * (0.72 + 0.18 * cos(a * 2 + t * 0.06)))
            p.oval(q.x, q.y, 2.8, 1.4, 0xfffcda, 0.54)
        }
    }

    private func rings(_ p: Painter, _ c: V, _ r: Double, _ style: Surface, _ front: Bool) {
        let bands: [(Double, Double, UInt32, Double)] = [
            (1.51, 0.41, style.stripe, 0.26), (1.44, 0.15, style.light, 0.68),
            (1.61, 0.08, style.stripe, 0.72), (1.76, 0.028, style.light, 0.85),
            (1.92, 0.09, style.light, 0.44), (2.04, 0.018, style.stripe, 0.74)
        ]
        for (distance, width, color, alpha) in bands {
            var arc = [V]()
            for j in 0...44 {
                let angle = Double(j) * .pi / 44 + (front ? 0 : .pi)
                let radius = r * distance
                let point = V(radius * cos(angle), radius * 0.24 * sin(angle))
                arc.append(c + rotate(point, style.axis))
            }
            p.line(arc, max(0.8, width * r), color, alpha * (front ? 1 : 0.72))
        }
    }

    private func world(_ p: Painter, _ planet: Item, _ point: V, _ i: Int, _ t: Double, _ focus: Int) {
        let c = project(point)
        let style = surface(planet)
        let r = radius(planet, point)
        let light = atan2(sun.y - c.y, sun.x - c.x)
        let unit = polar(light)
        if style.ringed { rings(p, c, r, style, false) }
        p.oval(c.x, c.y, r + 6, r + 6, style.stripe, 0.08)
        p.oval(c.x, c.y, r + 1.4, r + 1.4, style.stripe, 0.43)
        for k in 0...7 {
            let u = Double(k) / 7
            let center = c + unit * (u * r * 0.52)
            let h = r * (1 - 0.54 * u)
            let color = mix(style.shade, style.body, min(1, u * 2.2))
            p.oval(center.x, center.y, h, h, mix(color, style.light, u * u * 0.85))
        }

        // A bowed latitude tapers to the sphere at both ends.
        func latitude(_ x: Double, _ y: Double) -> V {
            let extent = sqrt(max(0, 1 - y * y))
            let curve = (1 - x * x) * (1 - y * y) * 0.115
            return c + rotate(V(x * extent, y + curve) * r, style.axis)
        }
        if style.name == "clay" || style.name == "honey" {
            // Craters turn with the surface and narrow towards the limb.
            for k in 0..<12 {
                let angle = Double(k) * 2.4 + t * 0.095
                let depth = cos(angle)
                guard depth > 0 else { continue }
                let y = 0.71 * sin(Double(k) * 1.73)
                let q = latitude(0.83 * sin(angle), y)
                let h = r * (0.085 + 0.049 * cos(Double(k)))
                let w = h * depth
                let edge = q - unit * (w * 0.35)
                p.oval(edge.x, edge.y, w, h, style.light, 0.53 * depth)
                p.oval(q.x, q.y, w, h, style.shade, 0.49 * depth)
            }
        } else {
            clouds(p, r, style, t, i, latitude)
        }

        // Layer curved shadows over the bands, preserving a sliver of reflected light.
        for k in 0..<3 {
            var shadow = [V]()
            let phase = point.y / max(1, point.length) * 0.41 + Double(k - 1) * 0.19
            for j in 0...28 {
                let a = Double.pi * (0.5 + Double(j) / 28)
                shadow.append(c + polar(light + a, r))
            }
            for j in 0...28 {
                let a = Double.pi * (Double(j) / 28 - 0.5)
                shadow.append(c + rotate(V(phase * cos(a), sin(a)) * r, light))
            }
            p.poly(shadow, 0x171631, 0.25)
        }
        let rim = (-12...12).map { c + polar(light + Double($0) * 0.09, r - 0.6) }
        p.line(rim, r * 0.036, style.light, 0.83)
        if style.ringed { rings(p, c, r, style, true) }

        let moons = (i == 0 ? 1 : 0) + (focus > i ? 1 : 0) + (focus > i + limit ? 1 : 0)
        for j in 0..<moons {
            let a = Double(i) * 2.4 + Double(j) * 2.1 + t * (0.29 - 0.055 * Double(j))
            let d = r * (style.ringed ? 2.28 : 1.58) + Double(j) * 12
            let moon = c + rotate(V(cos(a), 0.64 * sin(a)) * d, style.axis)
            let size = 3.2 + r * 0.062
            let lit = moon + unit * (size * 0.3)
            p.oval(moon.x, moon.y, 2 * size, 2 * size, style.stripe, 0.10)
            p.oval(moon.x, moon.y, size, size, style.shade)
            p.oval(lit.x, lit.y, 0.8 * size, 0.84 * size, style.light)
        }
    }

    private func clouds(_ p: Painter, _ r: Double, _ style: Surface, _ t: Double,
                        _ i: Int, _ latitude: (Double, Double) -> V) {
        for k in 0..<9 {
            let y = -0.88 + Double(k) * 0.193
            let width = k % 3 == 1 ? 0.155 : 0.042
            var strip = [V]()
            for j in 0...16 { strip.append(latitude(Double(j) / 8 - 1, y)) }
            for j in (0...16).reversed() {
                let wave = 0.014 * sin(Double(j) + t * 0.21 + Double(k))
                strip.append(latitude(Double(j) / 8 - 1, y + width + wave))
            }
            p.poly(strip, k % 3 == 0 ? style.shade : style.stripe, 0.37)
        }
        let spot = latitude(0.58 * sin(t * 0.12 + Double(i)), 0.22)
        p.oval(spot.x, spot.y, r * 0.17, r * 0.09, style.light, 0.52)
        p.oval(spot.x, spot.y, r * 0.115, r * 0.055, style.shade, 0.44)

    }
}
