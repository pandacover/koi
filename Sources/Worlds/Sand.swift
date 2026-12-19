import Foundation

public struct Sand: Scene {
    public init() {}

    public var hint: String {
        "Drag to rake or move stones. Click for ripples. Click the lantern to smooth the sand."
    }

    private struct Rock {
        let center: V
        let width: Double
        let height: Double
        let lean: Double
        let color: UInt32

        init(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ lean: Double, _ color: UInt32) {
            center = V(x, y)
            self.width = width
            self.height = height
            self.lean = lean
            self.color = color
        }
    }

    private static let rocks = [
        Rock(565, 507, 76, 119, 0.20, 0x676962),
        Rock(681, 541, 54, 48, -0.16, 0x858579),
        Rock(1082, 656, 88, 72, -0.25, 0x5a6160),
        Rock(970, 704, 40, 42, 0.15, 0x817e72),
        Rock(1089, 404, 49, 65, 0.22, 0x767770)
    ]

    private enum Target { case sand, stone(Int), lantern }
    private var target: Target?
    private var origin = V(0, 0)
    private var grip = V(0, 0)
    private var moved = false
    private var lifted: Int?
    private var lift = 0.0
    private var dust = V(0, 0)
    private var settling = 0.0
    private var sweep = 0.0

    private func position(_ i: Int, _ s: ProgressState) -> V {
        let home = Self.rocks[i].center
        return V(s.values["x\(i)"] ?? home.x, s.values["y\(i)"] ?? home.y)
    }

    private func depthOrder(_ s: ProgressState) -> [Int] {
        Self.rocks.indices.sorted { position($0, s).y < position($1, s).y }
    }

    // Thumbnails draw before the first simulation step. Keep the untouched
    // garden available to both renderers without writing it to the journal.
    private static let initialMarks: [Item] = {
        var marks = [Item]()
        for row in 0..<3 {
            for j in 0...76 {
                let x = 40 + Double(j) * 20
                let y = 546 + 54 * Double(row) + 95 * sin(x * 0.0045 - 0.8)
                marks.append(Item(j == 0 ? "rake" : "trail", V(x, y), 0))
            }
        }
        for i in [0, 2, 4] {
            marks.append(Item("ring", Sand.rocks[i].center, 0, i == 4 ? 103 : 146))
        }
        return marks
    }()

    // Evict a complete mark at the stroke limit, or shorten the oldest
    // stroke at the point limit, preserving its first-point marker.
    private func trim(_ s: inout ProgressState, newMark: Bool) {
        if newMark, s.items.lazy.filter({ $0.kind != "trail" }).count > 13 {
            let next = s.items.dropFirst().firstIndex { $0.kind != "trail" } ?? s.items.count
            s.items.removeFirst(next)
        }
        while s.items.count > 960 {
            s.items.removeFirst()
            if s.items.first?.kind == "trail" { s.items[0].kind = "rake" }
        }
    }

    private func hit(_ point: V, _ s: ProgressState) -> Target? {
        for i in depthOrder(s).reversed() {
            let rock = Self.rocks[i]
            let d = point - position(i, s)
            let x = d.x / (rock.width + 6)
            let y = (d.y + rock.height * 0.34) / (rock.height * 0.72 + 9)
            if x * x + y * y <= 1.05 { return .stone(i) }
        }
        let dx = abs(point.x - 1330)
        if (164...354).contains(point.y), dx < (point.y < 244 ? 91 : 55) { return .lantern }
        guard (32...1568).contains(point.x), (277...910).contains(point.y) else { return nil }
        return .sand
    }

    private func moveRock(_ i: Int, to point: V, _ s: inout ProgressState) {
        let rock = Self.rocks[i]
        var q = point
        // Leave a grip on each stone even in a tightly arranged group.
        for j in Self.rocks.indices where j != i {
            let other = position(j, s)
            let delta = q - other
            let d = max(delta.length, 0.001)
            let gap = (rock.width + Self.rocks[j].width) * 0.75
            if d < gap { q = other + delta * (gap / d) }
        }
        q.x = min(1510, max(90, q.x))
        let back = (q.x < 352 || abs(q.x - 1330) < 150) ? 396.0 : 302.0
        q.y = min(884, max(back, q.y))
        for j in Self.rocks.indices where j != i {
            let gap = (rock.width + Self.rocks[j].width) * 0.69
            if q.distance(to: position(j, s)) < gap { return }
        }
        s.values["x\(i)"] = q.x
        s.values["y\(i)"] = q.y
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        switch e.kind {
        case .hover: return
        case .down:
            origin = e.point
            moved = false
            target = hit(origin, s)
            if target != nil && s.values["prepared"] == nil {
                s.items = Self.initialMarks
                s.values["prepared"] = 1
            }
            if case let .stone(i) = target {
                grip = origin - position(i, s)
                lifted = i
                lift = 0.35
            }
            return
        case .up, .drag: break
        }
        guard let target else { return }
        let ending = e.kind == .up
        let start = !moved && e.point.distance(to: origin) > 5
        if start { moved = true }
        defer { if ending { self.target = nil } }
        switch target {
        case .lantern:
            if ending && !moved {
                s.items.removeAll()
                sweep = 1
            }
            return
        case .stone(let i):
            if moved {
                moveRock(i, to: e.point - grip, &s)
                if ending {
                    dust = position(i, s)
                    settling = 1
                }
                return
            }
        case .sand:
            if moved {
                if start { s.items.append(Item("rake", origin, f.now)) }
                let x = min(1568, max(32, e.point.x))
                let q = V(x, min(910, max(277, e.point.y)))
                if let last = s.items.last, last.point.distance(to: q) >= (ending ? 2 : 9) {
                    s.items.append(Item("trail", q, f.now))
                }
                trim(&s, newMark: start)
                return
            }
        }
        if ending {
            var center = origin
            var radius = 113.0
            if case let .stone(i) = target {
                center = position(i, s)
                radius = Self.rocks[i].width + 72
            }
            let margin = min(center.y - 249, 942 - center.y)
            s.items.append(Item("ring", center, f.now, min(radius, margin / 0.63)))
            trim(&s, newMark: true)
        }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if !f.playing { target = nil }
        if case .stone = target {
            lift = min(1, lift + dt * 7)
        } else {
            lift = max(0, lift - dt * 8)
            if lift == 0 { lifted = nil }
        }
        settling = max(0, settling - dt * 2.1)
        sweep = max(0, sweep - dt * 0.9)
    }

    private func groove(_ p: Painter, _ points: [V], _ shade: UInt32, _ light: UInt32) {
        p.line(points, 5, shade, 0.13)
        p.line(points, 2.3, shade, 0.37)
        p.line(points.map { $0 + V(0.7, 2.2) }, 1.7, light, 0.74)
    }

    private func rake(_ p: Painter, _ samples: [V], _ sand: UInt32, _ shade: UInt32, _ light: UInt32) {
        guard samples.count > 1 else { return }
        var path = samples
        for _ in 0..<2 {
            let old = path
            for j in 1..<(old.count - 1) {
                path[j] = old[j] * 0.5 + (old[j - 1] + old[j + 1]) * 0.25
            }
        }
        let normals = path.indices.map { j -> V in
            let d = path[min(j + 1, path.count - 1)] - path[max(0, j - 1)]
            let v = V(-d.y / 0.63, d.x)
            return V(v.x, v.y * 0.63) * (1 / max(v.length, 0.01))
        }
        p.line(path, 49, sand)
        for tooth in -2...2 {
            let offset = Double(tooth) * 10.5
            let points = path.indices.map { path[$0] + normals[$0] * offset }
            groove(p, points, shade, light)
        }
    }

    private static let circle = (0...64).map { i -> V in
        let a = Double(i) * Double.pi / 32
        return V(cos(a), sin(a) * 0.63)
    }

    private func patterns(_ p: Painter, _ s: ProgressState, _ sand: UInt32, _ shade: UInt32, _ light: UInt32) {
        var stroke = [V]()
        let marks = s.values["prepared"] == nil ? Self.initialMarks : s.items
        for mark in marks {
            if mark.kind != "trail" {
                rake(p, stroke, sand, shade, light)
                stroke.removeAll(keepingCapacity: true)
            }
            if mark.kind == "ring" {
                let q = mark.point
                let r = mark.value
                p.oval(q.x, q.y, r + 4, r * 0.63 + 3, sand)
                for j in 0..<6 {
                    let radius = r - Double(j) * min(11, r / 7)
                    groove(p, Self.circle.map { q + $0 * radius }, shade, light)
                }
            } else {
                stroke.append(mark.point)
            }
        }
        rake(p, stroke, sand, shade, light)
    }

    private func stone(_ p: Painter, _ i: Int, _ base: V, _ n: Double) {
        let rock = Self.rocks[i]
        let w = rock.width
        let h = rock.height
        let height = lifted == i ? lift : 0
        let dark = mix(0x433530, 0x070e20, n)
        let cast = w * 0.2 + height * 11
        for k in 0..<4 {
            let scale = 1.44 - 0.15 * Double(k) + height * 0.15
            p.oval(base.x + cast, base.y + cast * 0.55, w * scale, w * scale * 0.38, dark, 0.095)
        }
        p.oval(base.x, base.y + 4, w, w * 0.32, dark, 0.52 * (1 - height))
        func point(_ x: Double, _ y: Double) -> V {
            let lean = rock.lean * min(1, max(0, -y))
            let dy = y < 0 ? y * h : y * w
            return V(base.x + w * (x + lean), base.y + dy - height * 18)
        }
        let body = mix(rock.color, 0x27354a, n)
        let facet = mix(body, 0x090f18, 0.36)
        let pearl = mix(0xede6ce, 0x9dbac9, n)
        let a = point(-0.98, -0.23), b = point(-0.66, -0.82)
        let c = point(-0.28, -1), d = point(0.36, -0.91)
        let e = point(0.81, -0.56), g = point(1, -0.19)
        let j = point(0.89, 0.11), k = point(0.45, 0.27)
        let l = point(-0.44, 0.24), m = point(-0.95, 0.08)
        let peak = point(-0.25, -0.6), ridge = point(0.33, -0.69)
        let foot = point(0.07, 0.14)
        p.poly([a,b,c,d,e,g,j,k,l,m], body)
        p.poly([b,c,d,ridge,peak], pearl, 0.42)
        p.poly([a,b,peak,point(-0.55, -0.26),m], pearl, 0.24)
        p.poly([ridge,d,e,g,j,k,foot], facet)
        p.poly([g,j,k,l,m,foot,point(0.48, -0.06)], dark, 0.46)
        p.poly([peak,ridge,foot,point(-0.12, -0.35)], facet, 0.36)
        p.line([b,c,d], 1.8, pearl, 0.65)
        p.line([a,point(-0.63, -0.35),point(-0.47, -0.3),peak], 1.3, pearl, 0.36)
        for j in 0..<9 {
            let t = Double(i * 11 + j)
            let q = point(0.61 * sin(t * 13), -0.37 + 0.31 * cos(t * 7))
            p.oval(q.x, q.y, 1 + w / 58, 1.1, j.isMultiple(of: 3) ? facet : pearl, 0.34)
        }
        if i == 0 || i == 2 || i == 4 {
            for j in 0..<5 {
                let x = -0.8 + 0.15 * Double(j)
                let q = point(x, -0.02 + 0.052 * sin(Double(j) * 4))
                let r = w * (0.15 - abs(x + 0.5) * 0.18)
                p.oval(q.x, q.y, r, r * 0.74, mix(0x616b41, 0x233537, n))
                p.oval(q.x - 2, q.y - 3, r * 0.9, r * 0.5, mix(0x9b9d5a, 0x41575c, n))
            }
        }
    }

    private func backdrop(_ p: Painter, _ n: Double) {
        p.gradient(mix(0xebd9bf, 0x172539, n), mix(0xffedcb, 0x8695a0, n))
        let sun = mix(0xfff2d8, 0xecf3ea, n)
        p.oval(1040, 76, 88, 88, sun, 0.07)
        p.oval(1040, 76, 55, 55, sun, 0.13)
        p.oval(1040, 76, 36, 36, sun)
        for layer in 0..<3 {
            let z = Double(layer)
            var ridge = [V(0, 221)]
            for j in 0...100 {
                let x = Double(j) * 16
                let y = 85 + 33 * z + sin(x * 0.008 + z * 2) * 31
                let crest = 11 * sin(x * 0.021 - z) + 3 * cos(x * 0.103)
                ridge.append(V(x, y + crest))
            }
            ridge.append(V(1600, 221))
            p.poly(ridge, mix(0x627e78, 0x0f1e33, n), 0.22 + 0.13 * z)
        }
        let slate = mix(0x485253, 0x172131, n)
        let edge = mix(0x919888, 0x455469, n)
        p.rect(0, 170, 1600, 73, mix(0xbfae91, 0x3c4854, n))
        p.rect(0, 179, 1600, 19, slate, 0.28)
        p.rect(0, 230, 1600, 15, slate)
        for j in 0...10 {
            let x = Double(j) * 160
            p.rect(x, 180, 10, 56, slate, 0.57)
            p.rect(x, 180, 2, 56, sun, 0.24)
        }
        p.rect(0, 156, 1600, 29, slate)
        p.rect(0, 151, 1600, 6, edge)
        p.rect(0, 177, 1600, 9, mix(0x343837, 0x121927, n))
        for j in 0...28 {
            let x = Double(j) * 57
            p.line([V(x, 158), V(x - 5, 176)], 5, edge, 0.5)
            p.oval(x - 5, 178, 6, 4.5, edge, 0.74)
        }
    }

    private func pine(_ p: Painter, _ f: Frame) {
        let n = f.night
        let bark = mix(0x52443a, 0x17242d, n)
        p.poly([V(89,315), V(167,257), V(139,207), V(208,163), V(211,111), V(321,74),
                V(231,124), V(236,176), V(177,215), V(211,263), V(189,313)], bark)
        p.line([V(127,297), V(177,260), V(154,211), V(218,169), V(219,124)], 5, 0xd8b681, 0.21)
        p.line([V(169,222), V(277,210), V(338,164), V(402,156)], 11, bark)
        p.line([V(215,165), V(124,127), V(61,127)], 13, bark)
        p.line([V(183,253), V(116,237), V(60,189)], 12, bark)
        let pads = [V(52,184), V(124,102), V(294,62), V(342,148), V(438,142), V(272,190)]
        for (i, q) in pads.enumerated() {
            let wind = sin(f.t * 0.85 + Double(i)) * 2.1
            let w = [102.0, 119, 141, 83, 79, 78][i]
            let deep = mix(0x253e37, 0x10212b, n)
            let green = mix(0x436651, 0x1d3540, n)
            let tips = mix(0x83925d, 0x3e5656, n)
            p.oval(q.x, q.y + 10, w, w * 0.19, deep)
            for j in -3...3 {
                let u = Double(j) / 3
                let x = q.x + w * 0.8 * u + wind
                let y = q.y + w * (u * u * 0.14 - 0.1) + 4 * sin(x * 0.14)
                p.oval(x, y, w * 0.29, w * 0.20, green)
                p.oval(x - 4, y - w * 0.10, w * 0.24, w * 0.105, tips, 0.74)
            }
        }
    }

    private func lantern(_ p: Painter, _ f: Frame) {
        let n = f.night
        let gray = mix(0x878678, 0x3c4958, n)
        let dark = mix(0x54564f, 0x1d2939, n)
        let pale = mix(0xc2baa1, 0x667688, n)
        p.oval(1349, 342, 85, 19, dark, 0.34)
        p.oval(1330, 335, 58, 15, dark)
        p.oval(1330, 329, 57, 13, gray)
        p.poly([V(1291,330), V(1308,307), V(1311,269), V(1349,269), V(1352,307), V(1369,330)], gray)
        p.poly([V(1332,330), V(1332,269), V(1349,269), V(1352,307), V(1369,330)], dark)
        p.line([V(1314,291), V(1311,310), V(1304,322)], 4, pale, 0.61)
        p.oval(1330, 277, 55, 10, dark)
        p.oval(1330, 271, 57, 10, pale)
        p.rect(1292, 215, 76, 54, dark)
        p.rect(1292, 218, 50, 52, gray)
        let glow = 0.22 + n * 0.70 + 0.04 * sin(f.t * 3)
        p.rect(1300, 228, 35, 35, 0xffcf7a, glow)
        p.rect(1349, 228, 13, 35, 0xffae57, glow)
        p.rect(1315, 226, 4, 40, dark)
        p.rect(1298, 243, 39, 4, dark)
        p.poly([V(1235,215), V(1295,190), V(1330,163), V(1365,190), V(1425,215),
                V(1375,226), V(1285,226)], dark)
        p.poly([V(1235,215), V(1295,190), V(1330,163), V(1365,190), V(1425,215)], gray)
        p.poly([V(1235,215), V(1295,190), V(1330,163), V(1304,204)], pale)
        p.line([V(1238,214), V(1421,214)], 3, pale)
        p.oval(1330, 172, 21, 8, dark)
        p.oval(1330, 160, 12, 13, gray)
        p.oval(1326, 155, 6, 4, pale)
        for i in 1...5 {
            let r = Double(i) * 21
            p.oval(1323, 246, r, r, 0xffb34d, (n + sweep) * 0.066)
        }
    }

    private func bank(_ p: Painter, _ center: V, _ w: Double, _ n: Double) {
        let deep = mix(0x3c4a34, 0x142631, n)
        let moss = mix(0x687644, 0x284347, n)
        let light = mix(0x9d9f55, 0x40595a, n)
        p.oval(center.x + 17, center.y + 13, w * 1.06, w * 0.34, 0x101827, 0.16)
        p.oval(center.x, center.y, w, w * 0.33, deep)
        for i in -3...3 {
            let u = Double(i) / 3
            let x = center.x + w * u * 0.82
            let y = center.y + w * (0.07 * cos(u * 11) - 0.08)
            let r = w * (0.33 - 0.12 * abs(u))
            p.oval(x, y, r, r * 0.71, moss)
            p.oval(x - r * 0.11, y - r * 0.23, r * 0.86, r * 0.44, light, 0.72)
        }
    }

    private func blooms(_ p: Painter, _ count: Int, _ n: Double) {
        let sprigs = [V(1219,308), V(212,318), V(1480,270), V(300,289),
                      V(1397,327), V(61,288), V(1266,290), V(248,328)]
        for (i, q) in sprigs.prefix(max(0, count)).enumerated() {
            let petal = mix(i.isMultiple(of: 2) ? 0xe38475 : 0xfad6bb, 0x935f77, n)
            for j in 0..<5 {
                let a = Double(j) * 1.25664
                p.oval(q.x + 6 * cos(a), q.y + 5 * sin(a), 5, 4.5, petal)
            }
            p.oval(q.x, q.y, 3.5, 3, mix(0xffdb89, 0xc19971, n))
        }
    }

    private func feedback(_ p: Painter, _ f: Frame, _ s: ProgressState, _ light: UInt32) {
        if sweep > 0 {
            let y = 245 + (1 - sweep) * 695
            for j in 0..<5 {
                p.rect(0, y - Double(j) * 8, 1600, 8, light, (0.3 - Double(j) * 0.06) * sweep)
            }
        }
        if settling > 0 {
            for j in 0..<12 {
                let angle = Double(j) * 2.4
                let r = (1 - settling) * 60 + 35 + 13 * sin(angle * 3)
                let y = dust.y + r * 0.42 * sin(angle) - 12 * sin(settling * .pi)
                p.oval(dust.x + r * cos(angle), y, 2.3, 1.6, light, settling)
            }
        }
        if case .sand = target, moved, let mark = s.items.last {
            let q = mark.point
            for j in 0..<7 {
                let a = Double(j) * 2.4 + f.t * 4
                p.oval(q.x + 23 * cos(a), q.y + 14 * sin(a), 2, 1.5, light, 0.84)
            }
        }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let n = f.night
        let sand = mix(0xe2d1ae, 0x526175, n)
        let shadow = mix(0x785e43, 0x0c1727, n)
        let light = mix(0xfff2d1, 0x95abbc, n)
        backdrop(p, n)
        p.rect(0, 245, 1600, 701, sand)
        patterns(p, s, sand, shadow, light)
        for j in 0..<78 {
            let x = Double((j * 587 + j * j * 11) % 1601)
            let y = 249 + Double((j * 181 + j * j * 37) % 691)
            let r = 1.2 + Double(j % 5) * 0.58
            p.oval(x, y, r, r * 0.42, j.isMultiple(of: 3) ? light : shadow, 0.23)
        }
        for j in 0..<6 {
            let h = Double(j + 1) * 16
            p.rect(0, 245, 1600, h, 0x172331, 0.045)
            p.rect(0, 946 - h * 0.62, 1600, h * 0.62, shadow, 0.035)
        }
        feedback(p, f, s, light)
        p.oval(278, 346, 234, 46, 0x162a2c, 0.075)
        p.oval(382, 329, 189, 29, 0x162a2c, 0.055)
        bank(p, V(113, 278), 242, n)
        bank(p, V(1509, 262), 165, n)
        bank(p, V(1314, 304), 147, n)
        pine(p, f)
        lantern(p, f)
        blooms(p, s.focus, n)
        for i in depthOrder(s) where i != lifted {
            stone(p, i, position(i, s), n)
        }
        if let i = lifted { stone(p, i, position(i, s), n) }

        // Slow maple leaves catch the breeze from the open side of the garden.
        for j in 0..<5 {
            let t = f.t * 0.039 + Double(j) * 0.2
            let u = t - floor(t)
            let x = 100 + 930 * u + 71 * sin(t * 15)
            let y = 114 + 727 * u + 33 * cos(t * 25)
            let alpha = sin(u * .pi)
            let q = V(x, y)
            let tip = V(10 * cos(t * 21), 7 * sin(t * 21))
            p.oval(x + 10, y + 26, 8, 2.7, shadow, alpha * 0.18)
            p.poly([q - tip, q + V(-3,-5), q + tip, q + V(3,5)], mix(0xc37044, 0xa06e65, n), alpha)
            p.line([q - tip, q + tip], 1, light, alpha * 0.68)
        }
        let wood = mix(0x715344, 0x252938, n)
        p.rect(0, 946, 1600, 54, wood)
        p.rect(0, 946, 1600, 4, light, 0.48)
        p.rect(0, 982, 1600, 18, 0x161822, 0.41)
        for j in 0..<5 {
            let x = Double(j) * 368
            let y = 958 + Double(j % 3) * 5
            p.line([V(x,y), V(x + 96,y + 2), V(x + 268,y - 1), V(x + 357,y)], 2, light, 0.16)
        }
    }
}
