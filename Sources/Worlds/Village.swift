import Foundation

public struct Village: Scene {
    public init() {}

    public var hint: String {
        "Click snow to build a cottage. Click a cottage to tend its fire, or drag across cottages to light them."
    }

    private struct Plot {
        let foot: V
        let scale: Double
        let facing: Double
        let paint: UInt32
        let path: [V]

        init(_ x: Double, _ y: Double, _ scale: Double, _ paint: UInt32, _ lane: [V]) {
            foot = V(x, y)
            self.scale = scale
            self.paint = paint
            facing = x < 800 ? -1 : 1
            path = [V(x - 34 * facing * scale, y)] + lane
        }

        func contains(_ point: V) -> Bool {
            let x = (point.x - foot.x) * facing / scale
            let y = (point.y - foot.y) / scale
            let roof = max(-161, -154 - (x + 34) * 1.2, -161 + (x - 60) * 1.45)
            return x > -98 && x < 106 && y >= roof && y < 8
        }
    }

    // Paths share the same bends so footsteps always follow the packed snow.
    private static let square = V(816, 725)
    private static let bend = [V(737, 556), V(688, 593), V(676, 640), V(724, 699), square]
    private static let west = [V(633, 549)] + bend
    private static let east = [V(905, 545), V(827, 551)] + bend
    private static let plots = [
        Plot(322, 522, 0.74, 0x517c79, [V(372, 570), V(510, 552)] + west),
        Plot(591, 500, 0.69, 0xa34d41, west),
        Plot(982, 496, 0.70, 0xb37d46, [V(941, 537)] + east),
        Plot(1240, 522, 0.76, 0x97494e, [V(1188, 570), V(1060, 548), V(941, 537)] + east),
        Plot(477, 667, 1.09, 0xb9703d, [V(551, 716), V(630, 720), V(724, 699), square]),
        Plot(1113, 662, 1.03, 0x497171, [V(1030, 708), V(951, 722), square]),
        Plot(503, 852, 1.26, 0xa0463b, [V(598, 903), V(715, 896), V(850, 852), V(889, 797), square]),
        Plot(1203, 847, 1.23, 0x86604e, [V(1119, 891), V(984, 863), V(889, 797), square])
    ]

    private var preview: Int?
    private var tending: Int?
    private var rising: [Int: Double] = [:]
    private var sparks: [Int: Double] = [:]

    private func homes(_ s: ProgressState) -> [Item] {
        if !s.items.isEmpty { return s.items }
        return [1, 4, 5].map { Item("cottage", Self.plots[$0].foot, 0, $0 == 5 ? 0 : 1) }
    }

    private func site(at point: V, occupied: [V]) -> Int? {
        guard point.y > 380 && point.y < 960 else { return nil }
        let vacant = Self.plots.indices.filter { !occupied.contains(Self.plots[$0].foot) }
        func distance(_ i: Int) -> Double {
            let d = Self.plots[i].foot - point
            return abs(d.x) + 1.55 * abs(d.y - 43)
        }
        return vacant.min { distance($0) < distance($1) }
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        guard f.playing else { return }
        if e.kind == .up { tending = nil; return }
        if e.kind == .down { tending = nil }
        if e.kind == .drag {
            guard let start = tending else { return }
            // A stroke lights every cottage, including a lit one tapped at its start.
            if let j = s.items.firstIndex(where: { $0.point == Self.plots[start].foot }) {
                s.items[j].value = 1
            }
        }
        if s.items.isEmpty { s.items = homes(s) }
        preview = nil
        for i in Self.plots.indices.reversed() {
            let plot = Self.plots[i]
            guard plot.contains(e.point),
                  let j = s.items.firstIndex(where: { $0.point == plot.foot }) else { continue }
            if e.kind == .hover { return }
            if e.kind == .down { tending = i }
            if e.kind == .drag && s.items[j].value > 0 { return }
            let light = e.kind == .drag || s.items[j].value == 0
            s.items[j].value = light ? 1 : 0
            sparks[i] = light ? 0.9 : nil
            return
        }
        guard let i = site(at: e.point, occupied: s.items.map({ $0.point })) else { return }
        if e.kind == .hover { preview = i }
        if e.kind == .down {
            s.items.append(Item("cottage", Self.plots[i].foot, f.now))
            rising[i] = 0.48
        }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if s.items.isEmpty { s.items = homes(s) }
        if !f.playing { preview = nil; tending = nil }
        if !rising.isEmpty { rising = rising.mapValues { $0 - dt }.filter { $0.value > 0 } }
        if !sparks.isEmpty { sparks = sparks.mapValues { $0 - dt }.filter { $0.value > 0 } }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let n = f.night
        let cottages = homes(s)
        let occupied = Self.plots.indices.filter { i in cottages.contains { $0.point == Self.plots[i].foot } }
        let snow = mix(0xfff8ef, 0x9bb5cf, n)
        let shade = mix(0x869fbc, 0x253b5c, n)
        landscape(p, f)
        let road = mix(0xd9c7be, 0x586787, n)
        func lane(_ points: [V], _ width: Double) {
            p.line(points, width + 6, shade, 0.45)
            p.line(points, width, road)
            p.line(points, width * 0.68, snow, 0.24)
        }
        lane([V(770, 1030), V(779, 974), V(850, 852), V(889, 797), Self.square], 40)
        lane(Self.bend, 24)
        lane([V(219, 743), V(373, 714), V(551, 716), V(630, 720), V(724, 699),
              Self.square, V(951, 722), V(1030, 708), V(1240, 713), V(1360, 746)], 26)
        for i in occupied {
            let plot = Self.plots[i]
            let junctions = [Self.bend[0], V(551,716), V(1030,708), V(850,852), V(889,797)]
            if let end = plot.path.firstIndex(where: { junctions.contains($0) }) {
                lane(Array(plot.path[...end]), plot.scale * 19)
            }
        }
        p.oval(817, 721, 96, 29, road)
        p.oval(810, 717, 85, 22, snow, 0.25)

        if f.playing, let i = preview {
            let plot = Self.plots[i]
            let a = plot.foot, k = plot.scale
            p.oval(a.x, a.y - 6, 100 * k, 18 * k, shade, 0.48)
            for x in [-79.0, 79.0] {
                let b = a + V(x, 0) * k
                p.line([b, b - V(0, 26 * k)], 6 * k, 0x916151)
                p.oval(b.x, b.y - 27 * k, 5 * k, 3 * k, snow)
            }
        }

        func tree(_ x: Double, _ y: Double, _ height: Double) {
            fir(p, V(x, y), height, n)
        }
        tree(177, 536, 150)
        tree(451, 508, 96)
        tree(1090, 500, 106)
        tree(1397, 546, 165)
        func row(_ range: Range<Int>) {
            for i in occupied where range.contains(i) {
                let plot = Self.plots[i]
                let lit = cottages.contains { $0.point == plot.foot && $0.value > 0 }
                cottage(p, f, plot, i, lit)
            }
        }
        row(0..<4)
        let walkers = occupied.compactMap { i -> Walker? in
            if rising[i] != nil { return nil }
            return walk(i, f.t)
        }.sorted { $0.point.y < $1.point.y }
        for w in walkers where w.point.y < 645 { resident(p, w, f) }
        tree(80, 693, 296)
        tree(209, 664, 205)
        tree(328, 644, 130)
        tree(1277, 637, 124)
        tree(1371, 661, 213)
        tree(1544, 694, 322)
        row(4..<6)
        fir(p, V(833, 660), 211, n, focus: s.focus, time: f.t)
        sled(p, V(221, 743), n)
        sled(p, V(1360, 746), n)
        for w in walkers where w.point.y >= 645 && w.point.y < 761 { resident(p, w, f) }
        tree(70, 901, 380)
        tree(296, 865, 211)
        tree(1448, 884, 285)
        row(6..<8)
        for w in walkers where w.point.y >= 761 { resident(p, w, f) }
        fence(p, V(22, 915), 1, n)
        fence(p, V(1580, 924), -1, n)
        tree(146, 1063, 367)
        tree(1586, 1048, 445)
    }

    private func landscape(_ p: Painter, _ f: Frame) {
        let n = f.night
        func tint(_ day: UInt32, _ night: UInt32) -> UInt32 { mix(day, night, n) }
        p.gradient(tint(0x90afc6, 0x101a37), tint(0xffdbbd, 0x79698b))
        let sun = tint(0xffedcb, 0xe4f1ff)
        for i in 1...9 {
            let r = 43 + Double(i * i) * 3.5
            p.oval(1045, 221, r, r, sun, 0.058)
        }
        p.oval(1045, 221, 42, 42, sun)
        if n > 0 {
            for i in 0..<21 {
                let x = Double(i * 613 % 1583)
                let y = Double(i * i * 107 % 211) + 24
                let r = 1.15 + 0.48 * sin(f.t + x)
                p.oval(x, y, r, r, 0xfff9e9, 0.73 * n)
            }
        }
        for i in 0..<6 {
            let x = Double(i * 473 % 1591) + 85 * sin(f.t * 0.021 + Double(i))
            let y = 210 + Double(i * 57 % 112)
            p.oval(x, y, 149, 5, sun, 0.22)
            p.oval(x + 80, y - 9, 79, 7, sun, 0.17)
        }
        p.poly([V(0,300), V(175,225), V(459,324), V(617,253), V(681,284),
                V(791,226), V(889,291), V(932,282), V(1069,348), V(1357,228),
                V(1600,320), V(1600,520), V(0,520)], tint(0xc8c8d5, 0x455074))
        let crest = tint(0xffeadb, 0x8394b0)
        p.poly([V(667,291), V(791,226), V(889,291), V(804,257), V(812,283),
                V(773,258), V(736,287), V(750,266)], crest, 0.85)
        let rock = tint(0x9eacc2, 0x2f405e)
        p.poly([V(0,259), V(95,286), V(282,169), V(387,251), V(427,238), V(576,344),
                V(661,321), V(925,413), V(1114,336), V(1257,247), V(1304,268),
                V(1425,184), V(1600,305), V(1600,560), V(0,560)], rock)
        p.poly([V(282,169), V(387,251), V(427,238), V(576,344), V(393,302),
                V(412,334), V(336,297), V(355,331)], crest, 0.6)
        p.poly([V(115,274), V(282,169), V(387,251), V(320,218), V(340,257),
                V(277,205), V(231,263), V(239,222)], crest)
        p.poly([V(1304,268), V(1425,184), V(1600,305), V(1484,247), V(1515,293),
                V(1425,216), V(1340,316), V(1376,243)], crest, 0.88)
        p.poly([V(0,325), V(319,371), V(507,344), V(920,420), V(1309,338),
                V(1600,284), V(1600,540), V(0,540)], tint(0x8196ac, 0x263555))
        for layer in 0...1 {
            var ridge = [V(-20, 580)]
            let near = layer == 1
            for i in 0...104 {
                let x = Double(i) * 16 - 16
                let slope = 61 * cos(x * 0.0038) + 12 * sin(x * 0.012)
                let y = (near ? 424.0 : 393.0) - slope * (near ? 0.6 : 1)
                let h = (near ? 43.0 : 26.0) + 21 * sin(Double(i * i + layer))
                ridge += [V(x - 9, y), V(x, y - h), V(x + 9, y)]
            }
            ridge.append(V(1632, 580))
            p.poly(ridge, near ? tint(0x476775, 0x1b3048) : tint(0x708894, 0x283e58))
        }
        let snow = tint(0xf5f1eb, 0x788eae)
        let blue = tint(0xc7d6e1, 0x455e7e)
        p.poly([V(0,394), V(283,435), V(533,432), V(874,474), V(1125,439),
                V(1347,443), V(1600,389), V(1600,1000), V(0,1000)], blue)
        p.poly([V(0,441), V(405,513), V(900,476), V(1384,469), V(1600,419),
                V(1600,1000), V(0,1000)], snow)
        p.poly([V(0,487), V(660,572), V(1131,547), V(1600,467), V(1600,576),
                V(1127,593), V(547,601), V(0,648)], blue, 0.66)
        p.poly([V(0,748), V(325,697), V(760,779), V(1211,735), V(1600,683),
                V(1600,1000), V(0,1000)], blue, 0.64)
        p.oval(872, 914, 713, 148, snow, 0.85)
        p.oval(74, 1007, 655, 114, blue)
        p.oval(1532, 1048, 513, 160, blue)
    }

    private func fir(_ p: Painter, _ base: V, _ height: Double, _ n: Double,
                     focus: Int? = nil, time: Double = 0) {
        func at(_ x: Double, _ y: Double) -> V { base + V(x, -y) * height }
        let green = mix(0x315960, 0x142c3c, n)
        let frost = mix(0xe6edf0, 0x88a4c4, n)
        p.oval(base.x - height * 0.11, base.y, height * 0.48, height * 0.063, 0x344969, 0.27)
        p.line([base, at(0, 0.4)], height * 0.064, mix(0x554449, 0x19283c, n))
        for i in 0..<4 {
            let h = 0.1 + Double(i) * 0.19
            let w = 0.355 - Double(i) * 0.062
            let top = at(0, min(1, h + 0.47))
            p.poly([top, at(-w, h + 0.02), at(-0.09, h + 0.04), at(-0.12, h),
                    at(w * 0.57, h + 0.02), at(w, h + 0.06)], green)
            p.poly([top, at(-w * 0.93, h + 0.082), at(-w * 0.42, h + 0.13),
                    at(-w * 0.59, h + 0.072), at(w * 0.19, h + 0.1),
                    at(w * 0.12, h + 0.069), at(w * 0.85, h + 0.122)], frost)
            if height > 210 {
                p.poly([top, at(-w * 0.93, h + 0.082), at(-w * 0.42, h + 0.13),
                        at(-w * 0.59, h + 0.072), at(0, h + 0.098)], 0x577692, 0.4)
            }
        }
        guard let focus = focus, focus > 0 else { return }
        let tip = at(0, 1)
        p.oval(tip.x, tip.y, 24, 24, 0xffce6d, 0.2)
        p.poly([tip + V(0,-16), tip + V(4,-4), tip + V(13,0), tip + V(4,4),
                tip + V(0,16), tip + V(-4,4), tip + V(-13,0), tip + V(-4,-4)], 0xffeb9c)
        for i in 0..<min(focus, 4) {
            let w = 0.103 + Double(i) * 0.056
            for j in 0...6 {
                let u = Double(j) / 3 - 1
                let b = at(w * u, 0.71 - Double(i) * 0.19 + 0.064 * u * u)
                let glow = 0.23 + 0.1 * sin(time * 2 + Double(j + i))
                if j % 2 == 0 { p.oval(b.x, b.y, 9, 9, 0xffbe56, glow) }
                p.oval(b.x, b.y, 2.6, 2.6, j % 3 == 0 ? 0xff9262 : 0xffed9e)
            }
        }
    }

    private func cottage(_ p: Painter, _ f: Frame, _ plot: Plot, _ index: Int, _ lit: Bool) {
        let n = f.night
        let k = plot.scale
        let rise = (rising[index] ?? 0) / 0.48
        let vertical = k * (1 - 0.95 * rise * rise)
        func at(_ x: Double, _ y: Double) -> V { plot.foot + V(x * plot.facing * k, y * vertical) }
        func patch(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ c: UInt32) {
            let b = at(x, y)
            p.rect(b.x - w * k * 0.5, b.y, w * k, h * vertical, c)
        }
        let snow = mix(0xfffbf3, 0xb8cce4, n)
        let trim = mix(0x65403a, 0x221f31, n)
        let paint = mix(plot.paint, 0x19243f, n * 0.61)
        let flash = sparks[index] ?? 0
        let pulse = 0.5 + 0.28 * sin(f.t * 4 + Double(index)) + 0.2 * sin(f.t * 7.3)
        let glass: UInt32 = lit ? mix(0xffad49, 0xffef9d, pulse) : mix(0x446078, 0x162337, n)
        let base = plot.foot
        p.oval(base.x - 18 * k, base.y - 3, 123 * k, 16 * k, 0x32496c, 0.28)
        if lit {
            let door = at(-34, 6)
            p.oval(door.x, door.y, 64 * k, 16 * k, 0xffb652, 0.26 + 0.22 * n)
            for j in 0..<5 {
                let u = (f.t * 0.21 + Double(j) / 5).truncatingRemainder(dividingBy: 1)
                let drift = u * u * 47 + sin(u * 7 + f.t) * 7
                let a = at(58, -161 - 112 * u)
                let r = (5 + u * 17) * k
                p.oval(a.x + drift * k, a.y, r, r * 1.24, 0xfff7eb, (1 - u) * 0.56)
            }
        }
        p.poly([at(-85,0), at(-85,-73), at(-34,-139), at(18,-73), at(18,0)], paint)
        p.poly([at(18,0), at(18,-74), at(92,-87), at(92,-12)], mix(paint, 0x241c33, 0.33))
        p.line([at(-84,-5), at(18,-5), at(92,-17)], 7 * k, trim)
        p.line([at(-83,-67), at(18,-67), at(92,-79)], 6 * k, trim)
        patch(-34, -51, 32, 51, trim)
        patch(-34, -46, 23, 45, mix(0x93614c, 0x423343, n))
        patch(-34, -40, 12, 12, glass)
        p.line([at(-51,0), at(-17,0)], 6 * k, snow)
        func pane(_ x: Double, _ y: Double) {
            let a = at(x, y)
            if lit {
                p.oval(a.x, a.y, 25 * k, 29 * k, 0xffb441, 0.15 + pulse * 0.09 + flash * 0.25)
            }
            patch(x, y - 16, 27, 34, trim)
            patch(x, y - 13, 20, 26, glass)
            patch(x, y - 13, 2, 26, trim)
            patch(x, y - 2, 20, 2, trim)
            p.line([at(x-14,y+16), at(x+14,y+16)], 4 * k, snow)
        }
        pane(-65, -38)
        pane(-2, -38)
        pane(55, -46)
        let attic = at(-34, -91)
        p.oval(attic.x, attic.y, 13 * k, 13 * vertical, trim)
        p.oval(attic.x, attic.y, 9 * k, 9 * vertical, glass)
        patch(-34, -100, 2, 18, trim)
        let roof = mix(0xd6e4ef, 0x7091b3, n)
        p.poly([at(-34,-143), at(45,-156), at(106,-84), at(24,-70)], roof)
        p.line([at(-94,-69), at(-34,-143), at(24,-70), at(104,-83)], 11 * k, trim)
        p.line([at(-94,-76), at(-34,-149), at(45,-161), at(105,-91)], 10 * k, snow)
        p.line([at(-34,-149), at(24,-77), at(53,-82), at(65,-82), at(104,-91)], 11 * k, snow)
        patch(58, -161, 17, 40, trim)
        patch(55, -159, 11, 36, mix(0xb76851, 0x6d4151, n))
        patch(58, -165, 24, 9, trim)
        p.line([at(46,-165), at(70,-165)], 5 * k, snow)
        if rise > 0 {
            for j in 0...7 {
                let x = Double(j) * 31 - 108
                let a = at(x, 0)
                p.oval(a.x, a.y - 11 * (1 - rise), 18 * k, 12 * k, snow, rise)
            }
        }
    }

    private struct Walker {
        let id: Int
        let point: V
        let direction: Double
        let walking: Bool
        let carrying: Bool
    }

    private func walk(_ i: Int, _ time: Double) -> Walker? {
        let plot = Self.plots[i]
        var path = plot.path
        // Some neighbours visit the sleds for logs, others stop by the spruce.
        if i == 4 {
            path = Array(path.prefix(2)) + [V(373, 714), V(235, 738)]
        } else if i == 5 {
            path = Array(path.prefix(2)) + [V(1240, 713), V(1345, 740)]
        } else {
            path.append(V(756 + Double(i * 23 % 120), 692))
        }
        let speed = 23.0 + Double(i * 3 % 8)
        var length = 0.0
        for j in 1..<path.count { length += path[j].distance(to: path[j - 1]) }
        let trip = length / speed
        let elapsed = (time + 8.7 * Double(i + 1)).truncatingRemainder(dividingBy: trip * 2 + 12)
        if elapsed > trip * 2 + 4 { return nil }
        let returning = elapsed > trip + 4
        let distance = returning ? trip * 2 + 4 - elapsed : min(trip, elapsed)
        var left = distance * speed
        for j in 1..<path.count {
            let segment = path[j] - path[j - 1]
            if left <= segment.length || j == path.count - 1 {
                let b = path[j - 1] + segment * min(1, left / segment.length)
                let right = (segment.x > 0) != returning
                return Walker(id: i, point: b, direction: right ? 1 : -1,
                              walking: elapsed < trip || returning, carrying: returning && (i == 4 || i == 5))
            }
            left -= segment.length
        }
        return nil
    }

    private func resident(_ p: Painter, _ w: Walker, _ f: Frame) {
        let b = w.point
        let k = b.y / 670
        let stride = w.walking ? sin(f.t * 8 + Double(w.id)) : 0
        let bounce = abs(stride) * 2.5
        let coats: [UInt32] = [0x96484a, 0x30647b, 0xa8714a, 0x6a5072, 0xb13e36, 0xc08b30, 0x40615f, 0x894156]
        let coat = mix(coats[w.id], 0x212744, f.night * 0.38)
        let ink: UInt32 = 0x292940
        func at(_ x: Double, _ y: Double) -> V { b + V(x * w.direction, -y - bounce) * k }
        p.oval(b.x - 3, b.y, 11 * k, 3 * k, ink, 0.22)
        for sign in [-1.0, 1.0] {
            let foot = b + V(sign * (3 + 3 * stride), -1) * k
            p.line([at(2 * sign, 11), foot], 4.5 * k, ink)
        }
        p.poly([at(-5,24), at(5,24), at(9,8), at(-9,8)], coat)
        let head = at(1, 29)
        p.oval(head.x, head.y, 6.5 * k, 7 * k, 0xefba91)
        p.line([at(-5,33), at(5,33)], 7 * k, coat)
        let bobble = at(0, 38)
        p.oval(bobble.x, bobble.y, 3 * k, 3 * k, 0xffedca)
        p.line([at(-13,19 + stride), at(-5,24), at(6,24)], 4 * k, 0xffdc94)
        if w.carrying { p.line([at(2,15), at(14,17)], 7 * k, 0x754837) }
        p.line([at(-3,20), at(w.carrying ? 7 : 5 * stride, 13)], 5 * k, mix(coat, ink, 0.25))
    }

    private func sled(_ p: Painter, _ b: V, _ n: Double) {
        let wood = mix(0xa35d3c, 0x58384a, n)
        p.oval(b.x, b.y, 44, 7, 0x233450, 0.25)
        p.line([b + V(-30,0), b + V(27,0), b + V(36,-9)], 5, wood)
        p.line([b + V(-22,0), b + V(-22,-10), b + V(20,-10), b + V(20,0)], 5, wood)
        for i in 0..<3 {
            let a = b + V(Double(i * 5) - 23, -15 - Double(i * 8))
            p.line([a, a + V(39,0)], 10, 0x573e37)
            p.oval(a.x, a.y, 5, 5, wood)
        }
    }

    private func fence(_ p: Painter, _ b: V, _ side: Double, _ n: Double) {
        let wood = mix(0x946555, 0x3a3142, n)
        let snow = mix(0xfffaf1, 0x9cb5d3, n)
        let span = V(86 * side, 10)
        let a = b - V(0, 42)
        p.line([a, a + span * 6], 18, wood)
        p.line([a - V(0,10), a + span * 6 - V(0,10)], 9, snow)
        for i in 0...6 {
            let foot = b + span * Double(i)
            p.line([foot, foot - V(0,61)], 15, wood)
            p.oval(foot.x, foot.y - 66, 13, 7, snow)
        }
    }
}
