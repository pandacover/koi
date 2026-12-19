import Foundation

/// A misted pane looking onto a canal. Drawn strokes remove the fog layer,
/// so the tram, lights and moving water stay live through the cleared glass.
public struct RainWindow: Scene {
    public init() {}

    public var hint: String {
        "Drag to clear the glass. Tap to race two drops, then tap to give gold a nudge."
    }

    private struct Stroke {
        var points: [V]
        var touched: Double
    }

    private struct Racer {
        var point: V
        var speed = 50.0
        var trail: [V] = []
        var finish: Double?
    }

    private var press: V?
    private var drawing = false
    private var strokes: [Stroke] = []
    private var race: [Racer] = []
    private var raceTime = 0.0
    private var phase = 0.0
    private var nudge = 0.0
    private let goal = 817.0

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        switch e.kind {
        case .down:
            press = e.point
            drawing = false
        case .drag, .up:
            guard let start = press else { return }
            if !drawing && start.distance(to: e.point) > 6 {
                drawing = true
                if strokes.count >= 8 { strokes.removeFirst() }
                strokes.append(Stroke(points: [start], touched: f.t))
            }
            if drawing, let i = strokes.indices.last, let last = strokes[i].points.last,
               last.distance(to: e.point) >= 4 {
                if strokes[i].points.count >= 160 { strokes[i].points.removeFirst() }
                strokes[i].points.append(e.point)
                strokes[i].touched = f.t
            }
            if case .up = e.kind {
                if !drawing { tap(start, s) }
                press = nil
                drawing = false
            }
        case .hover:
            break
        }
    }

    private mutating func tap(_ point: V, _ s: ProgressState) {
        if race.isEmpty || race.allSatisfy({ $0.finish != nil }) {
            let x = min(1310, max(215, point.x))
            let y = min(455, max(174, point.y))
            race = [Racer(point: V(x, y)), Racer(point: V(x + 70, y))]
            phase = s.values["races", default: 0] * 4.1 + x * 0.015
            raceTime = 0
            nudge = 0
        } else if race[0].finish == nil && nudge <= 0 {
            race[0].speed = min(205, race[0].speed + 68)
            nudge = 0.5
        }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if !f.playing {
            press = nil
            drawing = false
        }
        strokes.removeAll { f.t - $0.touched >= 36 }
        guard !race.isEmpty else { return }
        let racing = race.contains { $0.finish == nil }
        raceTime += dt
        nudge -= dt
        for i in race.indices where race[i].finish == nil {
            var drop = race[i]
            if drop.trail.last.map({ $0.distance(to: drop.point) >= 5 }) ?? true {
                drop.trail.append(drop.point)
                if drop.trail.count > 25 { drop.trail.removeFirst() }
            }
            let wave = phase + Double(i) * 2.4 + raceTime * 3
            let target = 102 + Double(i) * 6 + 60 * sin(wave)
            drop.speed += (target - drop.speed) * dt * 2.2
            drop.point.x += sin(wave * 1.7) * 14 * dt
            drop.point.y += drop.speed * dt
            if drop.point.y >= goal {
                drop.finish = raceTime - (drop.point.y - goal) / drop.speed
                drop.point.y = goal
            }
            race[i] = drop
        }
        if let a = race[0].finish, let b = race[1].finish {
            if racing { s.values["races", default: 0] += 1 }
            if raceTime - max(a, b) > 1.5 { race.removeAll() }
        }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        skyline(p, f)
        canal(p, f)
        town(p, f, s)
        glass(p, f)
        racingDrops(p)
        sill(p, f, s)
    }

    private func skyline(_ p: Painter, _ f: Frame) {
        let n = f.night
        p.gradient(mix(0x688699, 0x121d38, n), mix(0xffd6ac, 0x976782, n))
        let pearl = mix(0xffedd2, 0xe5f1ff, n)
        for i in 0..<4 {
            let r = Double(4 - i) * 45
            p.oval(1022, 292, r, r, pearl, 0.05)
        }
        p.oval(1022, 292, 43, 43, pearl, 0.75)
        for i in 0..<13 {
            let a = Double(i)
            let x = (a * 619 + f.t * 2).truncatingRemainder(dividingBy: 2200) - 300
            p.oval(x, 292 + 107 * sin(a * 2), 160 + 85 * cos(a), 5 + a, pearl, 0.12)
        }
        for row in 0...1 {
            let k = Double(row)
            let peaks = (0...64).map { i -> V in
                let a = Double(i)
                let ridge = sin(a * 0.2 + k) * 58 + sin(a * 0.46) * 14
                return V(a * 25, 405 + ridge + k * 42)
            }
            p.poly(peaks + [V(1600, 617), V(0, 617)], mix(0x6b8292, 0x243153, n), 0.45)
        }
        let far = mix(0x74838b, 0x293653, n)
        for i in 0..<25 {
            let x = Double(i) * 64
            let h = 136 + 44 * sin(Double(i) * 5.1)
            p.rect(x, 615 - h, 66, h, far)
            p.poly([V(x, 616 - h), V(x+31, 591 - h), V(x+65, 616 - h)], far)
            p.rect(x + 15, 631 - h, 8, 12, 0xffcd93, 0.72)
        }
        // The clock follows local civil time, including after waking the Mac.
        let date = Date(timeIntervalSince1970: f.now)
        let local = f.now + Double(TimeZone.current.secondsFromGMT(for: date))
        let slate = mix(0x445e6a, 0x1e273f, n)
        let face = V(474, 360)
        p.rect(427, 302, 93, 220, mix(0xaf8973, 0x644b56, n))
        p.rect(427, 302, 18, 220, slate, 0.55)
        p.poly([V(408, 309), V(451, 245), V(474, 166), V(496, 245), V(539, 309)], slate)
        p.poly([V(474, 166), V(496, 245), V(539, 309), V(474, 309)], pearl, 0.17)
        p.oval(474, 166, 6, 6, 0xffd897)
        p.rect(418, 310, 111, 7, 0xffd698, 0.68)
        p.rect(420, 401, 107, 9, slate)
        p.oval(474, 360, 34, 34, slate)
        p.oval(474, 360, 28, 28, 0xffdfa9)
        for period in [3600.0, 43200.0] {
            let angle = local * 2 * Double.pi / period
            let end = V(sin(angle), -cos(angle)) * (period == 3600 ? 22 : 14)
            p.line([face, face + end], 3.5, slate)
        }
        p.oval(474, 360, 3.5, 3.5, slate)
    }

    private func canal(_ p: Painter, _ f: Frame) {
        let dark = mix(0x394f5b, 0x1a213b, f.night)
        let light: UInt32 = 0xffcf83
        p.rect(0, 609, 1600, 240, mix(0x789398, 0x36445d, f.night))
        for i in 0..<92 {
            let a = Double(i)
            let x = 803 + sin(5.7 * a) * 360 + sin(f.t + a) * 12
            let y = 616 + (a * 61).truncatingRemainder(dividingBy: 218)
            let hue = i % 4 == 0 ? light : dark
            p.oval(x, y, 7 + 32 * abs(sin(a * 2)), 2, hue, 0.42)
        }
        let arch = (0...32).map { index -> V in
            let a = Double(index) * Double.pi / 32
            return V(823 + 222 * cos(a), 650 - 73 * sin(a))
        }
        p.poly([V(601, 557), V(1045, 557)] + arch, dark)
        p.line(arch, 5, 0xf4b67b, 0.65)
        p.line([V(592, 555), V(1054, 555)], 6, dark)
        p.line([V(586, 480), V(1080, 480)], 2, dark)
        // The streetcar vanishes behind the waterfront houses.
        let x = 735 + 412 * sin(f.t * 0.12)
        p.line([V(x+38, 499), V(x+57, 480), V(x+77, 499)], 3, dark)
        p.rect(x, 498, 126, 53, mix(0xad5741, 0x833d39, f.night))
        p.rect(x-3, 495, 132, 7, dark)
        p.rect(x, 534, 126, 5, light)
        for i in 0..<6 {
            p.rect(x+6 + Double(i)*20, 508, 14, 20, light)
        }
    }

    private func town(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let dark = mix(0x334952, 0x171d31, f.night)
        let facades: [UInt32] = [0xa36656, 0xd1a17e, 0x718c8a, 0xb47a65, 0xd3b28b]
        let lamp: UInt32 = 0xffcf8c
        for i in 0..<10 {
            let j = i % 5
            let x = i < 5 ? Double(j) * 127 - 10 : 1017 + Double(j) * 127
            let y = 449 - 42 * sin(2.3 * Double(i))
            let wall = mix(facades[j], 0x333349, f.night * 0.88)
            p.rect(x, y, 129, 232, wall)
            p.rect(x, y, 16, 227, dark, 0.28)
            p.rect(x+90, y-55, 18, 47, wall)
            p.poly([V(x-5, y), V(x+31, y-47), V(x+98, y-47), V(x+133, y)], dark)
            p.rect(x, y, 129, 6, dark, 0.52)
            for k in 0..<6 {
                let left = x + 21 + Double(k % 3) * 35
                let top = y + 25 + Double(k / 3) * 56
                let lit = (k + i*3) % 4 < 2
                p.rect(left, top, 20, 32, lit ? lamp : dark, 0.87)
                if lit { p.rect(left, top+7, 20, 3, dark, 0.62) }
            }
        }
        p.rect(0, 642, 625, 203, dark)
        p.rect(1017, 642, 583, 203, dark)
        p.poly([V(625, 642), V(625, 845), V(310, 845)], 0x90a0a3, 0.26)
        p.poly([V(1017, 642), V(1017, 845), V(1332, 845)], 0x90a0a3, 0.26)
        // The waterfront cafe gains a lit bulb after each race.
        let lit = min(12, 2 + s.values["races", default: 0])
        p.rect(172, 562, 298, 95, dark)
        for i in 0..<12 {
            let x = 162 + Double(i) * 26
            p.rect(x, 548, 26, 30, i.isMultiple(of: 2) ? 0xb35943 : 0xf2c69a)
            if i.isMultiple(of: 2) { p.rect(x+23, 601, 35, 42, lamp, 0.82) }
            let y = 578 + 14 * sin(Double(i) * Double.pi / 11)
            if Double(i) < lit {
                p.oval(x+13, y, 13, 13, lamp, 0.18)
                p.oval(x+13, y, 5, 5, 0xffedb6)
            } else {
                p.oval(x+13, y, 4, 4, 0x85746a)
            }
        }
    }

    private func glass(_ p: Painter, _ f: Frame) {
        let mist = mix(0xcde2e6, 0x8ca4b7, f.night)
        // Subtract the union of the fingertip tracks from the condensation.
        // Span merging keeps crossings clear, even when drawing over a loop.
        if strokes.isEmpty {
            p.rect(0, 0, 1600, 840, mist, 0.32)
        } else {
            var rows = Array(repeating: [(Double, Double)](), count: 140)
            for stroke in strokes {
                let r = min(30, max(0, (36 - f.t + stroke.touched) * 3))
                for (a, b) in zip(stroke.points, stroke.points.dropFirst()) {
                    let d = b - a
                    let steps = min(300, Int(d.length / 7) + 1)
                    for j in 0...steps {
                        let center = a + d * (Double(j) / Double(steps))
                        let lo = max(0, Int((center.y - r) / 6))
                        let hi = min(140, Int((center.y + r) / 6) + 1)
                        if lo >= hi { continue }
                        for row in lo..<hi {
                            let dy = Double(row) * 6 + 3 - center.y
                            let dx = sqrt(max(0, r*r - dy*dy))
                            if dx > 0 { rows[row].append((center.x - dx, center.x + dx)) }
                        }
                    }
                }
            }
            var fillStart = 0.0
            for (i, spans) in rows.enumerated() where !spans.isEmpty {
                var x = 0.0
                let y = Double(i) * 6
                if y > fillStart { p.rect(0, fillStart, 1600, y - fillStart, mist, 0.32) }
                fillStart = y + 6
                for (left, right) in spans.sorted(by: { $0.0 < $1.0 }) {
                    if left > x { p.rect(x, y, left - x, 6, mist, 0.32) }
                    x = max(right, x)
                }
                if x < 1600 { p.rect(x, y, 1600 - x, 6, mist, 0.32) }
            }
            if fillStart < 840 { p.rect(0, fillStart, 1600, 840 - fillStart, mist, 0.32) }
        }
        for i in 0..<62 {
            let a = Double(i)
            let speed = 6 + 15 * (1 + sin(a * 3.3))
            let t = f.t * speed + a * 371
            let y = t.truncatingRemainder(dividingBy: 890) - 32
            let x = (a * 617).truncatingRemainder(dividingBy: 1600) + 3 * sin(t / 25)
            let r = 2.4 + speed / 9
            if speed > 24 {
                p.line([V(x, y), V(x-2, y-48)], r * 1.4, 0xeaeeee, 0.18)
            }
            bead(p, V(x, y), r, 0xbcd6dc)
        }
    }

    private func bead(_ p: Painter, _ v: V, _ r: Double, _ color: UInt32) {
        p.oval(v.x, v.y+1, r, r*1.33, 0x153140, 0.37)
        p.oval(v.x, v.y, r*0.94, r*1.18, color, 0.81)
        p.oval(v.x-r*0.31, v.y-r*0.48, r*0.28, r*0.35, 0xffffff, 0.96)
    }

    private func racingDrops(_ p: Painter) {
        guard race.count == 2 else { return }
        let mid = (race[0].point.x + race[1].point.x) / 2
        p.line([V(mid-91, goal), V(mid+91, goal)], 3, 0xfff6dd, 0.86)
        for (i, drop) in race.enumerated() {
            let color: UInt32 = i == 0 ? 0xffbf43 : 0x6be2ff
            let v = drop.point
            if drop.trail.count > 1 { p.line(drop.trail, 10, color, 0.42) }
            if let finish = drop.finish {
                let first = finish <= (race[1-i].finish ?? .infinity)
                if first { p.oval(v.x, v.y, 30, 18, 0xffeed6, 0.48) }
                let t = min(1, raceTime - finish)
                for j in 0..<9 {
                    let a = Double(j) * Double.pi / 8
                    let y = v.y - sin(a) * t * 156 + 132 * t * t
                    p.oval(v.x + cos(a) * t * 50, y, 4, 5, color, 1-t)
                }
            } else if i == 0 && nudge > 0 {
                p.oval(v.x, v.y, 22, 26, color, nudge)
            }
            bead(p, v, 13, color)
        }
    }

    private func sill(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let wood = mix(0x694d42, 0x281f2c, f.night)
        let deep = mix(0x392e30, 0x171722, f.night)
        p.rect(0, 0, 1600, 55, deep)
        p.rect(0, 0, 63, 840, wood)
        p.rect(1537, 0, 63, 840, wood)
        p.rect(0, 838, 1600, 162, wood)
        p.rect(0, 840, 1600, 7, 0xffd198, 0.6)
        p.rect(0, 952, 1600, 48, deep)
        // A stoneware cup and steam curling up from the ledge.
        let clay = mix(0xffdcaa, 0xc28772, f.night)
        p.oval(372, 899, 138, 16, deep, 0.65)
        p.oval(387, 893, 96, 12, clay)
        p.oval(455, 841, 33, 32, clay)
        p.oval(455, 841, 20, 19, deep)
        p.poly([V(314, 794), V(458, 794), V(443, 875), V(425, 893),
                V(347, 893), V(329, 875)], clay)
        p.oval(386, 794, 72, 15, clay)
        p.oval(386, 794, 63, 10, deep)
        for i in 0..<3 {
            let path = (0...20).map { j -> V in
                let t = Double(j) / 20
                let offset = sin(t * 9 - f.t + Double(i)) * 15 * t
                return V(360 + Double(i) * 24 + offset, 790 - 96 * t)
            }
            p.line(path, 6, 0xfff9e8, 0.25)
        }
        let leaf = mix(0x366658, 0x173b3c, f.night)
        for i in 0..<9 {
            let a = 0.33 + Double(i) * 0.31
            let stem = V(1270, 785)
            let tip = stem + V(cos(a), -sin(a)) * (179 + 47 * sin(a * 7))
            let mid = (tip + stem) * 0.5
            let side = V(sin(a), cos(a)) * 30
            p.poly([stem, mid + side, tip, mid - side], mix(leaf, 0x9abc79, 0.29 * abs(sin(a*4))))
            p.line([stem, mid, tip], 2, 0xcfe7a1, 0.32)
            if i < s.focus {
                for k in 0..<5 {
                    let angle = Double(k) * 1.257
                    p.oval(tip.x + cos(angle)*11, tip.y + sin(angle)*11, 9, 9, 0xffbb9c)
                }
                p.oval(tip.x, tip.y, 7, 7, 0xffe087)
            }
        }
        p.oval(1270, 901, 146, 17, deep, 0.65)
        p.poly([V(1170, 758), V(1370, 758), V(1345, 896), V(1195, 896)], 0xac5b43)
        p.rect(1164, 750, 212, 33, 0xcd7957)
        p.rect(1177, 783, 186, 10, 0x693937, 0.54)
    }
}
