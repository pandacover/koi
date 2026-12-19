import Foundation

public struct Planes: Scene {
    public init() {}

    public var hint: String {
        "Click to launch toward the bay, or drag to aim and throw. Ride the rising ribbons of air."
    }

    private struct Dart {
        var point: V
        var direction: Double
        var pitch: Double
        var speed: Double
        var ink: UInt32
        var draft = 0.0
        var bank = 0.0
        var wake: [V] = []
        var sample = 0.0
    }

    private var fleet = [Dart(point: V(485, 439), direction: 1, pitch: 0.12,
                              speed: 242, ink: 0xd85b43)]
    private var origin: V?
    private var target = V(0, 0)
    private var launches = 0
    private var glow = [0.0, 0.0, 0.0]

    private func unit(_ x: Double) -> Double { max(0, min(x, 1)) }

    private func ease(_ x: Double) -> Double {
        let a = unit(x)
        return a * a * (3 - 2 * a)
    }

    private func throwFrom(_ start: V, to end: V) -> Dart {
        let delta = end - start
        let aimed = delta.length > 9
        let dx = aimed && abs(delta.x) > 3 ? delta.x : 800 - start.x
        let angle = aimed ? atan2(-delta.y, abs(delta.x)) : 0.32
        let speed = aimed ? min(475, 224 + delta.length * 0.91) : 325
        let inks: [UInt32] = [0xd45642, 0x378787, 0xe3943d, 0x67588c, 0xc45570]
        return Dart(point: start, direction: dx < 0 ? -1 : 1,
                    pitch: max(-0.85, min(1.18, angle)), speed: speed,
                    ink: inks[launches % inks.count])
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        switch e.kind {
        case .down:
            origin = e.point
            target = e.point
        case .drag:
            target = e.point
        case .up:
            guard let start = origin else { return }
            let dart = throwFrom(start, to: e.point)
            if fleet.count >= 5 { fleet.removeFirst() }
            fleet.append(dart)
            launches += 1
            origin = nil
        case .hover:
            break
        }
    }

    // The visible streamlines and the force field share the same moving axis.
    private func axis(_ i: Int, _ y: Double, _ t: Double) -> Double {
        let phase = Double(i) * 2.4
        let drift = 58 * sin(0.29 * t + phase)
        let bend = 44 * sin(y * 0.012 + phase + t * 0.48)
        return 348 + Double(i) * 439 + drift + bend + (460 - y) * 0.18
    }

    private func wind(_ i: Int, _ point: V, _ t: Double) -> Double {
        let dx = point.x - axis(i, point.y, t)
        let height = ease((point.y - 230) / 175) * ease((785 - point.y) / 180)
        return height * ease(1 - abs(dx) / 149)
    }

    private func fly(_ dart: inout Dart, _ dt: Double, _ t: Double) {
        var lift = 0.0
        for i in 0..<3 { lift = max(lift, wind(i, dart.point, t)) }
        dart.draft += (lift - dart.draft) * (1 - exp(-5 * dt))

        // Resolve gravity along and across the flight path. A fast throw
        // trades speed for height, then noses over as the wings lose lift.
        let v = dart.speed
        let pressure = v * v
        let drag = 13 + 0.00072 * pressure
        let wing = 560 * pressure / (pressure + 218 * 218)
        let normal = wing - 290 * cos(dart.pitch) - 160 * dart.pitch
        // Ease steep throws into level flight near the top of the sky.
        let trim = 9 * ease((275 - dart.point.y) / 165) * max(0, dart.pitch + 0.12)
        let ground = ease((dart.point.y - 704) / 180)
        let flare = 5 * ground * max(0, 0.16 - dart.pitch)
        let turn = (normal + dart.draft * 69) / v - trim + flare
        dart.speed = max(75, v - (drag + 290 * sin(dart.pitch)) * dt)
        dart.pitch = min(1.24, max(-1.15, dart.pitch + turn * dt))

        let x = dart.direction * dart.speed * cos(dart.pitch)
        let y = -dart.speed * sin(dart.pitch) - 155 * dart.draft - 100 * ground
        dart.point = dart.point + V(x, y) * dt
        let roll = sin(t * 2.3 + dart.point.x * 0.009) * 0.24 + 0.56 * dart.draft
        dart.bank += (roll - dart.bank) * (1 - exp(-4 * dt))
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if !f.playing { origin = nil }
        let steps = max(1, Int(ceil(dt * 100)))
        let h = dt / Double(steps)
        for i in glow.indices { glow[i] *= exp(-1.65 * dt) }
        for index in fleet.indices {
            var dart = fleet[index]
            for sub in 0..<steps {
                dart.sample += h
                if dart.sample >= 0.05 {
                    dart.sample -= 0.05
                    if dart.wake.count >= 16 { dart.wake.removeFirst() }
                    dart.wake.append(dart.point)
                }
                fly(&dart, h, f.t - dt + Double(sub) * h)
            }
            for i in glow.indices {
                glow[i] = max(glow[i], wind(i, dart.point, f.t))
            }
            fleet[index] = dart
        }
        fleet.removeAll { d in
            d.point.x < -115 || d.point.x > 1715 || d.point.y > 1100 || d.point.y < -180
        }
        if fleet.isEmpty && origin == nil {
            let right = sin(f.t * 0.5) > 0
            let start = V(right ? -90 : 1690, 535 + 88 * sin(f.t * 0.73))
            fleet.append(Dart(point: start, direction: right ? 1 : -1,
                              pitch: 0.17, speed: 273, ink: 0xd85b43))
        }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        sky(p, f)
        for i in 0..<min(5, max(0, s.focus)) { balloon(p, f, i) }
        landscape(p, f)
        for i in 0..<3 { current(p, f, i) }
        for dart in fleet {
            let count = dart.wake.count
            for i in 0..<count {
                let b = i + 1 < count ? dart.wake[i + 1] : dart.point
                let a = Double(i + 1) / Double(count)
                p.line([dart.wake[i], b], 0.7 + 2 * a, 0xfff2cd, a * a * 0.57)
            }
            paper(p, f, dart)
        }
        if let start = origin {
            let aimed = throwFrom(start, to: target)
            var preview = aimed
            for i in 1...75 {
                fly(&preview, 0.01, f.t + Double(i - 1) * 0.01)
                if i % 5 == 0 {
                    let a = 1 - Double(i) / 80
                    p.oval(preview.point.x, preview.point.y, 3, 3, 0xfff9dc, a)
                }
            }
            paper(p, f, aimed)
        }
    }

    private func paper(_ p: Painter, _ f: Frame, _ d: Dart) {
        let angle = d.pitch + d.draft * 0.23 + 0.045
        let forward = V(d.direction * cos(angle), -sin(angle))
        let down = V(d.direction * sin(angle), cos(angle))
        func at(_ x: Double, _ y: Double) -> V { d.point + forward * x + down * y }
        let nose = at(91, 0)
        let far = at(-61, -53 + d.bank * 23)
        let fold = at(-42, -14)
        let keel = at(-36, 37 - d.bank * 7)
        let near = at(-87, 15 + d.bank * 32)
        let rim = at(-34, -7)
        let n = f.night
        let light = mix(0xfff9e2, 0xe2edff, n)
        let shade = mix(0xdb9880, 0x7783ae, n)
        let ink = mix(d.ink, 0x9fb3e3, n * 0.4)

        func stripe(_ a: V, _ b: V, _ c: UInt32, _ k: Double, _ w: Double) {
            let edge = b - a
            let side = nose - a
            p.poly([a + edge * k, a + edge * (k + w),
                    a + side * (k + w), a + side * k], c)
        }
        p.poly([nose, far, fold], mix(light, shade, 0.29))
        stripe(far, fold, ink, 0.24, 0.16)
        p.line([far, nose], 1.7, light)
        p.poly([fold, nose, keel], mix(shade, 0x352846, 0.38))
        p.poly([rim, nose, keel], shade)
        p.poly([keel, nose, at(-35, 26)], mix(shade, light, 0.43))
        p.poly([rim, near, nose], light)
        stripe(near, rim, ink, 0.26, 0.13)
        stripe(near, rim, ink, 0.45, 0.035)
        p.line([near, nose], 1.7, 0xffffff, 0.85)
        p.line([rim, nose], 1, 0xffffff, 0.65)
    }

    private func current(_ p: Painter, _ f: Frame, _ i: Int) {
        let t = f.t
        let phase = Double(i) * 2.4
        let active = glow[i]
        let color = mix(0xfff6cf, 0xc8f6ff, f.night)
        func point(_ u: Double, _ offset: Double) -> V {
            let y = 731 - 457 * u
            let curl = 1 + 0.35 * sin(u * 10 - t * 1.2 + phase)
            return V(axis(i, y, t) + offset * curl, y)
        }
        for lane in -1...1 {
            let offset = Double(lane) * 29
            let start = 0.07 * Double(lane)
            for k in 0..<6 {
                var path: [V] = []
                for j in 0...5 {
                    let u = Double(k * 5 + j) / 30
                    path.append(point(u + start, offset))
                }
                let fade = sin((Double(k) + 0.5) * .pi / 6)
                let strength = lane == 0 ? 0.38 : 0.23
                p.line(path, lane == 0 ? 2.3 : 1.2, color, fade * (strength + 0.4 * active))
            }
        }
        for j in 0..<12 {
            let seed = Double(j) * 1.7 + phase
            let raw = t * (0.25 + 0.045 * cos(seed)) + seed
            let u = raw - floor(raw)
            let offset = 52 * sin(seed * 5 + t * 0.85)
            let pos = point(u, offset)
            let along = point(u + 0.017, offset) - pos
            let across = V(-along.y, along.x) * (0.27 + active * 0.17)
            let a = sin(u * .pi) * (0.68 + active * 0.32)
            p.poly([pos + along, pos + across, pos - along * 1.7, pos - across], color, a)
        }
    }

    private func sky(_ p: Painter, _ f: Frame) {
        let n = f.night
        let t = f.t
        p.gradient(mix(0x68638d, 0x101631, n), mix(0xffad76, 0x755580, n))
        let sun = mix(0xfff6c6, 0xfff5e0, n)
        let glowColor = mix(0xffbb6e, 0xa4a4eb, n)
        for i in 1...38 {
            let r = Double(i) / 38
            let rx = 103 + 1410 * r * r
            let ry = 99 + 437 * r
            p.oval(1046, 452, rx, ry, glowColor, (0.046 - n * 0.03) * (1 - r))
        }
        if n > 0.01 {
            for i in 1...41 {
                let k = Double(i)
                let x = 800 + 779 * sin(41.77 * k)
                let y = 225 + 216 * sin(9.61 * k)
                let a = n * (0.47 + 0.29 * sin(k + t * 0.9))
                let r = 1.3 + 0.55 * sin(k * 2)
                p.oval(x, y, r, r, sun, a)
            }
        }
        let radius = 94 - 32 * n
        p.oval(1046, 452, radius + 9, radius + 9, sun, 0.14)
        p.oval(1046, 452, radius, radius, sun)

        // Thin, wind-sheared cloud banks with a warm lower rim.
        let banks = [V(85, 321), V(365, 246), V(810, 366), V(1445, 274),
                     V(1304, 476), V(560, 498), V(137, 447), V(945, 511)]
        for (i, base) in banks.enumerated() {
            let k = Double(i)
            let x = base.x + 57 * sin(t * 0.055 + k * 3)
            let y = base.y
            let w = 175 + 73 * cos(k * 3.7)
            let h = 21 + 10 * sin(k * 4.3)
            func c(_ dx: Double, _ dy: Double) -> V { V(x + dx * w, y + dy * h) }
            let rose = mix(0xf3a495, 0x66547d, n)
            let peach = mix(0xffdaa1, 0xb990af, n)
            let bottom = [c(-1.2, 0.16), c(-0.4, 0), c(0.6, -0.07), c(1, -0.2)]
            let crown = [c(0.38, -0.34), c(0.19, -0.65), c(-0.05, -0.53),
                         c(-0.28, -1), c(-0.57, -0.56), c(-0.72, -0.18)]
            p.poly(bottom + crown, rose, 0.49)
            p.poly([c(-1.2, 0.16), c(-0.42, -0.12), c(1, -0.2), c(0.21, 0.09)], peach, 0.65)
            p.line([c(-0.64, 0.41), c(0.52, 0.29)], 2.8, peach, 0.41)
            p.line([c(0.7, 0.27), c(1.24, 0.22)], 1.5, peach, 0.54)
            p.line([c(-0.16, 0.65), c(0.29, 0.59)], 1.4, peach, 0.5)
        }
    }

    private func balloon(_ p: Painter, _ f: Frame, _ i: Int) {
        let bases = [V(586, 315), V(687, 382), V(1334, 294), V(226, 400), V(895, 237)]
        let dyes: [UInt32] = [0xb55558, 0x477586, 0xd37a56, 0x76638a, 0x9f524d]
        let k = Double(i)
        let drift = V(46 * sin(f.t * 0.074 + k), 13 * sin(f.t * 0.25 + k * 3))
        let center = bases[i] + drift
        let scale = 0.72 + 0.27 * cos(k * 2.1)
        let shell = mix(dyes[i], 0x343457, f.night * 0.76)
        let stripe = mix(0xffd394, 0xf8985c, f.night)
        func at(_ x: Double, _ y: Double) -> V { center + V(x, y) * scale }
        for side in [-1.0, 1.0] {
            p.line([at(side * 9, 21), at(side * 3, 38)], scale, shell)
        }
        p.poly([at(-20, 8), at(-6, 30), at(6, 30), at(20, 8)], shell)
        p.oval(center.x, center.y, 22 * scale, 23 * scale, shell)
        p.oval(center.x, center.y, 14 * scale, 23 * scale, stripe, 0.83)
        p.oval(center.x, center.y, 7 * scale, 23 * scale, shell)
        let basket = at(-4, 36)
        p.rect(basket.x, basket.y, 8 * scale, 6 * scale, mix(shell, 0x312742, 0.52))
        p.oval(center.x, center.y + 22 * scale, 9 * scale, 10 * scale, stripe, f.night * 0.55)
    }

    private func landscape(_ p: Painter, _ f: Frame) {
        let n = f.night
        let t = f.t
        let ridges: [[Double]] = [
            [406.0, 502, 474, 535, 478, 553, 528, 595, 557, 586, 512, 462, 497, 398],
            [491.0, 510, 578, 548, 571, 610, 574, 606, 632, 596, 558, 545, 506, 471],
            [513.0, 575, 589, 633, 609, 645, 660, 677, 666, 654, 623, 586, 561, 541]
        ]
        let day: [UInt32] = [0xc98182, 0x996680, 0x6a5573]
        let night: [UInt32] = [0x50496e, 0x373a60, 0x262e50]
        for (i, peaks) in ridges.enumerated() {
            let color = mix(day[i], night[i], n)
            var edge: [V] = []
            for j in 0...156 {
                let k = Double(j)
                let a = min(j / 12, 12)
                let u = Double(j - a * 12) / 12
                let y = peaks[a] + (peaks[a + 1] - peaks[a]) * u
                let rock = 3 * sin(k * 4.7) + 2 * sin(k * 1.2 + Double(i))
                edge.append(V(k * 1600 / 156, y + rock))
            }
            p.poly(edge + [V(1600, 678), V(0, 678)], color)
            let light = mix(0xffbf8d, 0xb592b5, n)
            for j in 1...12 {
                let a = j * 12
                let side = j < 9 ? 1 : -1
                guard edge[a].y < edge[a + side * 8].y else { continue }
                var facet = (0...8).map { edge[a + side * $0] }
                facet.append(edge[a] + V(Double(side) * 42, 49))
                facet.append(edge[a] + V(Double(side) * 24, 21))
                p.poly(facet, light, 0.15)
            }
            for j in 0..<5 {
                let x = Double(j * 373 + i * 82)
                p.oval(x, 673, 267, 11 + 7 * cos(x), light, 0.076)
            }
        }

        let water = mix(0xe7a199, 0x544e76, n)
        let deep = mix(0x4c5274, 0x1b2545, n)
        let shine = mix(0xffebb2, 0xffddb8, n)
        for i in 0..<36 {
            p.rect(0, 676 + Double(i * 9), 1600, 10, mix(water, deep, Double(i) / 35))
        }
        for i in 0..<87 {
            let k = Double(i)
            let y = 680 + 318 * abs(sin(k * 3.73))
            let x = 800 + 805 * sin(k * 2.24) + 16 * sin(k + t * 0.31)
            let w = 26 + 22 * sin(k * 2.65)
            p.oval(x, y, w, 0.9 + (y - 675) * 0.005, i % 3 == 0 ? deep : shine, 0.23)
        }
        for i in 0..<52 {
            let k = Double(i)
            let u = k / 52
            let x = 1046 + (18 + 112 * u) * sin(k * 3.6 + t * 0.39)
            let y = 679 + 305 * u * u
            let w = 35 + 21 * cos(k + t * 1.13)
            p.oval(x, y, w, 1.7 + u, shine, 0.79 - u * 0.56)
        }
        shore(p, f)
    }

    private func shore(_ p: Painter, _ f: Frame) {
        let n = f.night
        let rock = mix(0x4a405f, 0x1b203c, n)
        let pine = mix(0x302e4b, 0x10182e, n)
        let edge = mix(0xb6696b, 0x494264, n)
        let lamp = mix(0xffdb92, 0xffcc7d, n)
        p.poly([V(0, 584), V(145, 628), V(323, 694), V(389, 701), V(472, 728),
                V(531, 740), V(570, 749), V(0, 753)], rock)
        p.poly([V(1600, 553), V(1435, 604), V(1370, 623), V(1300, 629),
                V(1252, 655), V(1196, 705), V(1131, 719), V(1600, 721)], rock)
        p.poly([V(1131, 719), V(1196, 705), V(1252, 655), V(1300, 629),
                V(1268, 666), V(1276, 682), V(1232, 692), V(1216, 712)], edge, 0.75)
        for i in 0..<21 {
            let k = Double(i)
            let x = 1494 - 11 * k + 83 * sin(k * 4.2)
            let y = 724 + 62 * abs(sin(k * 1.74))
            p.oval(x, y, 76 - 2 * k, 3, rock, 0.42)
        }
        for i in 0..<47 {
            let k = Double(i)
            let x = k * 10.3
            tree(p, V(x, 600 + 0.31 * x), (74 - k) * (0.8 + 0.4 * cos(k * 4)), rock)
            if i < 20 {
                tree(p, V(1600 - x, 570 + x * 0.29), (88 - 3 * k) * (1 + 0.33 * sin(k)), rock)
            }
        }

        // The lighthouse sits just inland from the sunlit cliff face.
        let wall = mix(0xfbd6ad, 0x93859a, n)
        p.poly([V(1303, 632), V(1314, 548), V(1334, 548), V(1345, 632)], wall)
        p.poly([V(1328, 548), V(1334, 548), V(1345, 632), V(1332, 632)], rock, 0.56)
        p.poly([V(1311, 571), V(1337, 571), V(1339, 587), V(1309, 587)], edge)
        p.rect(1312, 528, 24, 22, pine)
        p.rect(1315, 531, 18, 14, lamp)
        p.rect(1307, 548, 34, 5, pine)
        p.poly([V(1307, 529), V(1324, 513), V(1341, 529)], pine)
        p.line([V(1324, 506), V(1324, 518)], 2, pine)
        p.rect(1319, 612, 9, 20, pine)
        let pulse = pow(max(0, cos(f.t * 1.24)), 8.0)
        p.oval(1324, 538, 39, 39, lamp, 0.06 + 0.22 * pulse)
        p.oval(1324, 538, 19, 19, lamp, 0.18 + 0.5 * pulse)
        p.line([V(1278, 538), V(1370, 538)], 2, lamp, pulse * 0.74)

        p.poly([V(0, 696), V(228, 787), V(329, 860), V(560, 907), V(722, 975),
                V(873, 1000), V(0, 1000)], pine)
        p.poly([V(1600, 726), V(1428, 825), V(1324, 921), V(1114, 1000), V(1600, 1000)], pine)
        for i in 0..<35 {
            let k = Double(i)
            let x = k * 19
            let h = (182 - k * 4.5) * (0.77 + 0.36 * sin(k * 2.8))
            tree(p, V(x, 734 + x * 0.39), h, pine)
            if i < 23 {
                tree(p, V(1600 - x, 751 + x * 0.64), h * 0.86, pine)
            }
        }
    }

    private func tree(_ p: Painter, _ base: V, _ h: Double, _ color: UInt32) {
        var points = [base - V(0, h)]
        for side in [1.0, -1.0] {
            var branches: [V] = []
            for i in 1...5 {
                let u = Double(i) / 5
                let w = side * h * (0.05 + 0.15 * u)
                branches.append(base + V(w, h * (u - 1)))
                branches.append(base + V(w * 0.48, h * (u - 1.06)))
            }
            if side > 0 { points += branches } else { points += branches.reversed() }
        }
        p.poly(points, color)
    }
}
