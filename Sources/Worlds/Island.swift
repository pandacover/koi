import Foundation

/// A little orchard above the cloud sea. All hit tests use the same world
/// coordinates as the painting, including the moving butterflies.
public struct Island: Scene {
    private let meadow = V(800, 522)
    private let pond = V(896, 578)
    private let seat = V(586, 502)
    private let pier = V(766, 561)
    private let shores = [V(231, 485), V(1369, 462)]
    private var cast: (spot: V, start: Double)?
    private var stone: (from: V, to: V, start: Double)?
    private var ripple: (spot: V, start: Double)?
    private var sparkle: (spot: V, start: Double)?
    private var press: V?
    private var hover: V?
    private var resting = false
    private var help = "Plant on grass, tap the pond to fish or drag to skip stones. Catch a butterfly."

    public init() {}
    public var hint: String { help }

    private func inside(_ q: V, _ c: V, _ w: Double, _ h: Double) -> Bool {
        let d = q - c
        return V(d.x / w, d.y / h).length <= 1
    }

    private func butterfly(_ i: Int, _ t: Double) -> V {
        let a = Double(i) * 2.1 + t * 0.33
        let x = 793 + 306 * sin(a)
        let y = 423 + 78 * cos(2 * a) + 26 * sin(5 * a)
        return V(x, y)
    }

    private func unlocked(_ i: Int, _ s: ProgressState) -> Bool {
        let score = s.values["visits", default: 0] + Double(s.focus) * 2
        return score >= (i == 0 ? 1 : 5) || s.values["bridge\(i)"] != nil
    }

    private func age(_ plant: Item, _ f: Frame) -> Double {
        min(1, max(0, f.now - plant.born) / 259200 + plant.value)
    }

    private enum Place { case wing(Int), water, shore(Int), seat, sprout(Int), field, sky }

    private func place(_ q: V, _ f: Frame, _ s: ProgressState) -> Place {
        for i in 0..<3 where s.values["return\(i)", default: 0] <= f.now {
            if butterfly(i, f.t).distance(to: q) < 30 { return .wing(i) }
        }
        for i in shores.indices where unlocked(i, s) {
            if inside(q, shores[i] - V(0, 26), 126, 106) { return .shore(i) }
        }
        if inside(q, pond, 153, 53) { return .water }
        if inside(q, seat, 60, 35) || inside(q, V(932, 412), 111, 92) { return .seat }
        for i in s.items.indices {
            let plant = s.items[i]
            let crown = plant.point - V(0, 11 + age(plant, f) * 50)
            if q.distance(to: plant.point) < 26 || q.distance(to: crown) < 25 { return .sprout(i) }
        }
        if inside(q, meadow, 388, 134) && !inside(q, pond, 177, 64)
            && !inside(q, V(895, 652), 55, 54) && q.y > 463 {
            return .field
        }
        return .sky
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        let q = e.point
        hover = q
        let target = place(q, f, s)
        switch target {
        case .wing: help = "Catch a butterfly and it will follow you home."
        case .shore(let i):
            help = s.values["bridge\(i)"] == nil ? "Tap this island to build a bridge." : "Tap to light the bridge lanterns."
        case .water: help = "Tap to cast and wait for a bite, or drag across the pond to skip stones."
        case .seat: help = resting ? "Tap to return to the dock." : "Tap to rest in the shade."
        case .field: help = "Plant a seed. It grows over three days, or faster with watering."
        case .sprout(let i): help = age(s.items[i], f) >= 1 ? "Tap to harvest and replant." : "Tap the seedling to water it."
        case .sky: help = "Plant on grass, catch butterflies or fish. Tap nearby islands to build bridges."
        }
        switch e.kind {
        case .hover, .drag: return
        case .down:
            press = nil
            switch target {
            case .water: press = q; return
            case .wing(let i):
                s.values["return\(i)"] = f.now + 16
                s.values["wings", default: 0] += 1
            case .shore(let i):
                s.values["bridge\(i)"] = 1
                let key = "lamp\(i)"
                s.values[key] = s.values[key] == 1 ? 0 : 1
            case .seat: resting.toggle(); cast = nil
            case .field:
                if s.items.count >= 14 {
                    help = "Your orchard is full. Harvest a grown tree to replant."
                    return
                }
                s.items.append(Item("seed", q, f.now))
            case .sprout(let i):
                if age(s.items[i], f) >= 1 {
                    s.items.remove(at: i)
                    s.values["harvests", default: 0] += 1
                } else {
                    s.items[i].value += 0.25
                }
            case .sky: return
            }
            sparkle = (q, f.t)
        case .up:
            guard let a = press else { return }
            press = nil
            resting = false
            cast = nil
            stone = nil
            if a.distance(to: q) < 14 {
                cast = (a, f.t)
                ripple = (a, f.t)
                return
            }
            // Stop at the opposite bank, even for drags outside the pond.
            var end = q
            if !inside(q, pond, 153, 53) {
                end = a
                var outside = q
                for _ in 0..<14 {
                    let mid = (end + outside) * 0.5
                    if inside(mid, pond, 153, 53) { end = mid } else { outside = mid }
                }
            }
            stone = (a, end, f.t)
            ripple = (a, f.t)
        }
        s.values["visits", default: 0] += 1
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if !f.playing { press = nil; hover = nil }
        if let c = cast, f.t - c.start >= 2.6 {
            sparkle = (c.spot, f.t)
            ripple = (c.spot, f.t)
            s.values["fish", default: 0] += 1
            s.values["visits", default: 0] += 1
            cast = nil
        }
        if let k = stone {
            let u = min(1, max(0, f.t - k.start))
            let hop = floor(4 * u) / 4
            let start = k.start + hop
            if start > (ripple?.start ?? -1) { ripple = (k.from + (k.to - k.from) * hop, start) }
            if u == 1 { stone = nil }
        }
        if let r = ripple, f.t - r.start > 1 { ripple = nil }
        if let b = sparkle, f.t - b.start > 1 { sparkle = nil }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let a = IslandArt(p: p, t: f.t, n: f.night)
        a.sky()
        for i in shores.indices where unlocked(i, s) {
            let q = shores[i]
            a.shore(q, i == 0)
            if s.values["bridge\(i)"] != nil {
                let landing = i == 0 ? V(447, 523) : V(1153, 521)
                a.bridge(q + V(i == 0 ? 64 : -64, 0), landing, s.values["lamp\(i)"] == 1)
            }
        }
        a.rock(meadow, 416, 150, 334)
        a.meadow()
        a.tree()
        a.cottage(s.focus)
        a.pond(pond, s.values["fish", default: 0])
        a.dock()
        for plant in s.items.sorted(by: { $0.point.y < $1.point.y }) {
            a.sapling(plant.point, age(plant, f))
        }
        let body = resting ? seat : pier
        a.visitor(body, resting)
        let t = f.t
        if let c = cast {
            let u = t - c.start
            let tip = pier + V(31, -61)
            let bob = c.spot + V(0, (u < 1.8 ? 1 : 4) * sin(16 * u))
            p.line([pier + V(6, -15), tip], 3, 0x623f42)
            p.line([tip, (bob + tip) * 0.5 + V(0, 9), bob], 1.4, 0xfff9d6)
            p.oval(bob.x, bob.y - 2, 5, 6, 0xff684e)
            if u > 1.8 {
                let h = 40 * sin((u - 1.8) * Double.pi / 0.8)
                let b = c.spot + V((u - 2.2) * 62, -h)
                p.poly([b, b + V(18, -10), b + V(16, 7)], 0xffad57)
                p.oval(b.x, b.y, 13, 7, 0xffcd74)
                p.oval(b.x - 6, b.y - 2, 2, 2, 0x392648)
            }
        }
        if let k = stone {
            let u = min(1, max(0, t - k.start))
            let h = abs(sin(4 * Double.pi * u)) * (34 - 21 * u)
            let b = k.from + (k.to - k.from) * u
            p.oval(b.x, b.y, 5, 2, 0x294360, 0.35)
            p.oval(b.x, b.y - h, 5, 4, 0xffe8bb)
        }
        if let r = ripple {
            let v = max(0, min(1, t - r.start))
            a.ring(r.spot, 6 + v * 37, 1 - v)
        }
        if let b = sparkle {
            let v = max(0, min(1, t - b.start))
            for j in 0..<9 {
                let angle = Double(j) * 2.4
                let q = b.spot + V(cos(angle), sin(angle) - 1) * (42 * v)
                p.oval(q.x, q.y, 3, 4, 0xffeca3, 1 - v)
            }
        }
        for i in 0..<3 where s.values["return\(i)", default: 0] <= f.now {
            a.wing(butterfly(i, t), i, 1)
        }
        for j in 0..<Int(max(0, min(4, s.values["wings", default: 0]))) {
            let u = t + Double(j) * 1.6
            a.wing(body + V(40 * cos(u), -53 + 13 * sin(2 * u)), j, 0.5)
        }
        if f.playing, let q = hover {
            if case .sky = place(q, f, s) { return }
            a.ring(q, 14, 0.68)
        }
    }
}

private struct IslandArt {
    let p: Painter
    let t, n: Double
    private func tint(_ color: UInt32) -> UInt32 { mix(color, 0x1d2851, n * 0.62) }

    func sky() {
        p.gradient(mix(0x84bdd2, 0x17204c, n), mix(0xffdfb4, 0xb88ea8, n))
        if n > 0 {
            for i in 0..<57 {
                let k = Double(i)
                p.oval((k * 613).truncatingRemainder(dividingBy: 1600),
                       (k * 359).truncatingRemainder(dividingBy: 507), 1.6, 1.6,
                       0xfff6eb, n * (0.6 + 0.3 * sin(k + t)))
            }
        }
        let sun = mix(0xffefc9, 0xfff9ee, n)
        for j in 1...4 { p.oval(1146, 245, Double(j) * 51, Double(j) * 51, sun, 0.07) }
        p.oval(1146, 245, 64, 64, sun)
        for i in 0..<12 {
            let k = Double(i)
            let x = (k * 427 + t * 3).truncatingRemainder(dividingBy: 2300) - 350
            let y = 172 + k * 48
            let w = 55 + 12 * k
            p.oval(x, y, w, w * 0.07, sun, 0.18)
            p.oval(x + w * 0.3, y - w * 0.09, w * 0.7, w * 0.08, sun, 0.15)
        }
        for layer in 0...2 {
            let d = Double(layer)
            let color = mix(0x949abe, 0x424679, n)
            let y = 525 + d * 107
            var ridge = [V(-20, 1000)]
            for i in 0...36 {
                let k = Double(i) + d * 7
                let h = 55 * sin(k * 0.45) + 27 * sin(k * 1.64)
                ridge.append(V(Double(i) * 46 - 20, y + h))
            }
            ridge.append(V(1650, 1000))
            p.poly(ridge, color, 0.23 + d * 0.08)
            for j in 0..<13 {
                let k = Double(j)
                let x = 140 * k + 24 * sin(t * 0.08 + d) - 40
                let b = y + 54 + 38 * cos(k * 3.6 + d)
                let w = 117 + 32 * sin(k * 7 + d)
                p.oval(x, b, w, 49, mix(0xfff3df, 0x9186bc, n), 0.23)
            }
        }
        for j in 0..<5 {
            let k = Double(j)
            let x = 240 + k * 32 + 65 * sin(t * 0.09)
            let y = 282 + k * 10 + 13 * cos(k + t * 0.7)
            let h = sin(3 * t + k) * 6
            p.line([V(x - 10, y - h), V(x, y + 3), V(x + 10, y - h)], 2, tint(0x546580), 0.65)
        }
    }

    func rock(_ q: V, _ w: Double, _ h: Double, _ depth: Double) {
        let shades: [UInt32] = [0x544e67, 0x665772, 0x796178, 0x514e65, 0x926e78]
        let count = w > 200 ? 22 : 9
        var edge = [V]()
        var base = [V]()
        for j in 0...count {
            let k = Double(j)
            let angle = k * Double.pi / Double(count)
            let x = -cos(angle)
            edge.append(q + V(w * x, h * sin(angle) * 0.8))
            let v = 0.27 + 0.62 * sin(angle) + 0.11 * cos(5.1 * k)
            base.append(q + V(w * x * 0.76, depth * v))
        }
        for j in 0..<count {
            let v = Double(j) / Double(count)
            let shade = mix(shades[j % 5], 0xc6947d, 0.55 * v * v)
            let tl = edge[j], tr = edge[j + 1], bl = base[j], br = base[j + 1]
            p.poly([tl, tr, br, bl], tint(shade))
            p.poly([tl, br, bl], 0x211942, 0.22)
        }
        p.oval(q.x, q.y + 17, w, h, tint(0x466455))
        p.oval(q.x, q.y, w, h, tint(0x80a766))
        p.oval(q.x + w * 0.07, q.y - 9, w * 0.91, h * 0.93, tint(0xbad47c))
    }

    func shore(_ q: V, _ left: Bool) {
        rock(q, 117, 44, 129)
        if left {
            for i in -1...1 {
                let x = q.x + Double(i) * 43
                let y = q.y + Double(abs(i)) * 12 - 10
                let h = i == 0 ? 114.0 : 74.0
                p.line([V(x, y - h * 0.5), V(x, y)], 7, tint(0x79524b))
                for j in 0..<3 {
                    let b = y - Double(j) * h * 0.21 - 16
                    p.poly([V(x - 31, b), V(x, b - h * 0.55), V(x + 31, b)], tint(j == 0 ? 0x296664 : 0x41886b))
                }
            }
        } else {
            let b = q - V(0, 71)
            p.poly([q - V(28, 0), b - V(14, 0), b + V(14, 0), q + V(28, 0)], tint(0xffdc98))
            p.poly([b - V(24, 0), b - V(0, 29), b + V(24, 0)], tint(0xb34b46))
            for j in 0..<4 {
                let u = t * 0.56 + Double(j) * .pi / 2
                let d = V(cos(u), sin(u))
                p.line([b, b + d * 61], 3, tint(0x7d5444))
                p.line([b + d * 21, b + d * 57], 10, tint(0xfff3ce))
            }
            p.oval(b.x, b.y, 7, 7, tint(0x90544b))
        }
    }

    func bridge(_ a: V, _ b: V, _ lit: Bool) {
        func at(_ r: Double) -> V { a + (b - a) * r + V(0, 36 * sin(r * .pi)) }
        let knots = (0...10).map { at(Double($0) / 10) }
        p.line(knots, 18, tint(0x74464a))
        p.line(knots.map { $0 - V(0, 32) }, 3, tint(0x74464a))
        for (i, q) in knots.enumerated() {
            p.line([q - V(0, 7), q + V(0, 5)], 10, tint(0xd89a62))
            if i % 5 == 0 {
                let top = q - V(0, 37)
                p.line([q, top], 4, tint(0x70404a))
                if lit {
                    p.oval(top.x, top.y, 21, 21, 0xffbf61, 0.25)
                    p.oval(top.x, top.y, 5, 7, 0xffdc73)
                }
            }
        }
    }

    func meadow() {
        // A ribbon of ivy follows the near edge.
        for j in 1..<28 {
            let u = Double(j) * .pi / 28
            let x = 800 - 410 * cos(u), y = 522 + 149 * sin(u)
            let h = 10 + 12 * abs(sin(5.6 * Double(j)))
            p.oval(x, y, 22, h, tint(j % 2 == 0 ? 0x588858 : 0x729748))
            p.oval(x, y - 9, 21, h * 0.7, tint(0x9aba56))
            if j % 4 == 1 {
                p.line([V(x, y), V(x + 3, y + 50), V(x, y + 75)], 4, tint(0x4f7952))
                for k in 1...4 {
                    p.oval(x + (k % 2 == 0 ? 7 : -4), y + 17 * Double(k), 8, 10, tint(0x87a74d))
                }
            }
        }
        // A stream that falls away into the clouds.
        p.poly([V(889, 615), V(951, 615), V(925, 665), V(853, 665)], tint(0x70caca))
        for i in 0..<15 {
            let y = 661 + Double(i) * 22
            p.rect(853, y, 72, 22, tint(0x96dfe3), (15 - Double(i)) / 17)
        }
        for i in 0..<17 {
            let k = Double(i)
            let x = 855 + (k * 19).truncatingRemainder(dividingBy: 67)
            let dy = (t * 135 + k * 71).truncatingRemainder(dividingBy: 292)
            p.line([V(x, 662 + dy), V(x, 679 + dy)], 3, 0xfff9e8, 0.6 * (1 - dy / 292))
        }
        for j in 0..<67 {
            let k = Double(j)
            let u = k * 2.4, r = sqrt(k / 68)
            let x = 800 + 383 * cos(u) * r, y = 522 + 130 * sin(u) * r
            if x > 824 && x < 968 && y > 600 { continue }
            p.oval(x, y, 8, 3, tint(0x4d7f41), 0.4)
            if j % 3 != 0 {
                p.line([V(x, y), V(x + sin(t + u) * 3, y - 9)], 2, tint(0x6c903e))
                p.oval(x, y - 10, 4, 4, tint(j % 2 == 0 ? 0xffffcc : 0xff9867))
            }
        }
        for i in 0...7 {
            let u = Double(i) / 7
            p.oval(906 - 177 * u, 491 + 57 * u - 13 * sin(u * .pi), 17, 7, tint(0xeac98b))
        }
    }

    func tree() {
        p.oval(589, 470, 149, 39, tint(0x426357), 0.36)
        let wood = tint(0x714249)
        p.poly([V(590, 474), V(626, 446), V(632, 403), V(601, 366), V(576, 289),
                V(615, 320), V(669, 382), V(667, 449), V(703, 472), V(649, 466)], wood)
        p.line([V(651, 394), V(681, 349), V(751, 325), V(785, 278)], 19, wood)
        p.line([V(634, 383), V(561, 370), V(494, 320)], 13, wood)
        p.line([V(625, 363), V(664, 295), V(659, 254)], 11, wood)
        p.line([V(656, 449), V(660, 392), V(685, 353), V(728, 338)], 6, tint(0xd97b59))
        let crowns = [V(602, 306), V(510, 299), V(744, 285), V(650, 229), V(543, 246), V(637, 283)]
        for (j, q) in crowns.enumerated() {
            let x = q.x + sin(t + Double(j)) * 3
            let y = q.y
            p.oval(x, y + 19, 87, 37, tint(0xab5361))
            p.oval(x - 44, y, 67, 39, tint(0xd36367))
            p.oval(x + 44, y - 3, 66, 45, tint(0xeb7d6f))
            p.oval(x + 5, y - 21, 79, 46, tint(0xf58d77))
            p.oval(x + 39, y - 38, 56, 26, tint(0xffaf84))
            for k in 0..<8 {
                let u = Double(k) * 2.4 + Double(j)
                p.oval(x + 76 * cos(u), y + 37 * sin(u) - 13, 9, 5, tint(0xffd598), 0.6)
            }
        }
        for i in 0..<15 {
            let k = Double(i)
            let dy = (t * 32 + k * 43).truncatingRemainder(dividingBy: 203)
            let x = 470 + 20 * k + 16 * sin(t + k) + 0.35 * dy
            p.oval(x, 288 + dy, 5, 2.7, tint(0xffb595), 1 - dy / 220)
        }
        for x in [554.0, 615.0] { p.line([V(x, 483), V(x, 507)], 5, wood) }
        p.rect(545, 474, 80, 11, tint(0xaf6546))
        p.rect(544, 493, 83, 6, tint(0x7f4940))
    }

    func cottage(_ focus: Int) {
        p.oval(929, 477, 147, 31, tint(0x4a6c48), 0.42)
        for j in 0..<6 {
            let k = (t * 0.32 + Double(j) / 6).truncatingRemainder(dividingBy: 1)
            p.oval(974 + k * 61 + 8 * sin(6 * k), 333 - 123 * k, 7 + 24 * k, 12 + 11 * k, 0xfff4df, 0.54 * (1 - k))
        }
        let timber = tint(0x753f42)
        p.rect(960, 324, 27, 66, timber)
        p.rect(954, 320, 39, 12, tint(0xb25749))
        p.rect(907, 400, 125, 76, tint(0xc98f60))
        p.poly([V(820, 478), V(820, 399), V(884, 322), V(949, 399), V(949, 478)], tint(0xffdf9c))
        p.poly([V(884, 320), V(988, 332), V(1057, 414), V(943, 414)], tint(0xa84745))
        for j in 0..<6 {
            let d = Double(j)
            p.line([V(894 + d * 11, 329 + d * 15), V(988 + d * 11, 336 + d * 14)], 9, tint(0xd5644a))
        }
        let roof = [V(804, 412), V(883, 319), V(961, 413)]
        p.line(roof, 17, timber)
        p.line(roof.map { $0 - V(0, 5) }, 8, tint(0xf29458))
        p.oval(884, 374, 14, 14, timber)
        p.oval(884, 374, 10, 10, 0xffbd64)
        p.rect(889, 431, 34, 48, timber)
        p.oval(906, 432, 17, 14, timber)
        p.oval(912, 454, 3, 3, 0xffda86)
        for x in [853.0, 993.0] {
            p.rect(x - 19, 422, 38, 37, timber)
            p.rect(x - 15, 426, 30, 29, 0xffd277)
            p.rect(x - 2, 425, 4, 33, timber)
            p.rect(x - 17, 438, 34, 4, timber)
            p.oval(x, 440, 44, 44, 0xffb54a, n * 0.25)
        }
        if focus > 0 {
            let cord = [V(674, 368), V(725, 398), V(771, 409), V(821, 409)]
            p.line(cord, 2, timber)
            for j in 0..<min(8, focus) {
                let i = j / 3
                let q = cord[i] + (cord[i+1] - cord[i]) * (Double(j % 3 + 1) / 3)
                p.oval(q.x, q.y + 6, 16, 16, 0xffcf75, 0.25)
                p.oval(q.x, q.y + 6, 5, 8, 0xffdc88)
            }
        }
    }

    func pond(_ q: V, _ caught: Double) {
        p.oval(q.x, q.y - 4, 158, 56, tint(0x62886a))
        p.oval(q.x, q.y, 153, 52, tint(0x72d9d0))
        p.oval(q.x, q.y - 7, 137, 43, tint(0x4cabb1))
        p.oval(q.x - 11, q.y - 14, 110, 32, tint(0x428e9f))
        for i in 0..<16 {
            let k = Double(i)
            let x = q.x + 92 * cos(k * 2.4) + 9 * sin(t + k)
            let y = q.y + 31 * sin(k * 2.4)
            p.line([V(x, y), V(x + 18, y)], 2, 0xd6ffe7, 0.54)
        }
        for j in 0..<(2 + Int(max(0, min(5, caught)))) {
            let k = Double(j)
            let u = 0.47 * t + k * 2.4
            let x = q.x + (89 - k * 6) * sin(u)
            let y = q.y + 25 * cos(u * 2)
            let color: UInt32 = j % 2 == 0 ? 0xffae6d : 0xfff7c3
            let d = cos(u) > 0 ? 14.0 : -14.0
            p.oval(x, y, 10, 4, color, 0.86)
            p.poly([V(x, y), V(x - d, y - 5), V(x - d, y + 5)], color, 0.72)
        }
    }

    func dock() {
        for i in 0..<6 {
            let x = 708 + Double(i) * 13
            p.rect(x, 551, 12, 27, tint(0x76403a))
            p.rect(x, 545, 12, 27, tint(0xce885a))
        }
    }

    func visitor(_ q: V, _ resting: Bool) {
        let x = q.x, y = q.y - (resting ? 7 : 0)
        p.line([V(x, y - 6), V(x + 9, y + 1), V(x + 11, y + 10)], 7, tint(0x383b55))
        p.oval(x, y - 12, 12, 15, tint(0x405674))
        p.oval(x + 3, y - 29, 12, 12, tint(0xffc88b))
        p.oval(x + 9, y - 29, 1.7, 2, 0x42323f)
        p.line([V(x + 6, y - 21), V(x - 11, y - 21), V(x - 27, y - 18 + 4 * sin(t * 2))], 5, tint(0xe95035))
        p.oval(x, y - 36, 20, 5, tint(0xd19043))
        p.oval(x, y - 40, 13, 9, tint(0xffd374))
    }

    func sapling(_ q: V, _ age: Double) {
        let x = q.x, y = q.y - 11 - 50 * age
        p.oval(x, q.y, 15 + age * 14, 6, tint(0x5a784a), 0.68)
        p.line([q, V(x, y)], 3 + 6 * age, tint(0x80503e))
        let w = 7 + age * 20
        p.oval(x - w * 0.5, y, w, w * 0.8, tint(0x35805d))
        p.oval(x + w * 0.5, y - w * 0.5, w, w, tint(0x66ae5a))
        if age >= 1 {
            p.oval(x + 8, y - 15, 6, 6, tint(0xff7351))
            p.oval(x - 13, y - 3, 6, 6, tint(0xffac49))
        }
    }

    func ring(_ q: V, _ radius: Double, _ opacity: Double) {
        var loop = [V]()
        for i in 0...24 {
            let u = Double(i) * .pi / 12
            loop.append(q + V(cos(u), 0.43 * sin(u)) * radius)
        }
        p.line(loop, 2, 0xfffae6, opacity)
    }

    func wing(_ q: V, _ i: Int, _ scale: Double) {
        let w = scale * (8 + 4 * sin(t * 10 + Double(i)))
        let palette: [UInt32] = [0xffb245, 0xfffada, 0xff6d56, 0x9ee9eb]
        let color = palette[i]
        for sign in [-1.0, 1.0] {
            let x = q.x + sign * w * 0.68
            p.oval(x, q.y - 5 * scale, w * 0.85, 10 * scale, 0x683c47)
            p.oval(x, q.y - 5 * scale, w * 0.65, 8 * scale, color)
            p.oval(x, q.y + 6 * scale, w * 0.52, 5 * scale, color)
        }
        p.oval(q.x, q.y, 2 * scale, 7 * scale, 0x5b3840)
    }
}
