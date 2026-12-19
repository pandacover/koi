import Foundation

public struct Garden: Scene {
    private struct Flower {
        let head: V
        let size: Double
        let tint: UInt32
        let growth: Double
        let planted: Bool

        init(_ head: V, _ size: Double, _ tint: UInt32, _ growth: Double = 1, _ planted: Bool = false) {
            self.head = head
            self.size = size
            self.tint = tint
            self.growth = growth
            self.planted = planted
        }
    }

    private var lastSeed: V?
    private let colors: [UInt32] = [0xffb9ad, 0xffecbb, 0xe4c3ef, 0xffdfd4, 0xaadeda]
    private let capacity = 8

    public init() {}

    public var hint: String {
        "Click or drag to plant up to eight flowers. They open at dusk and draw fireflies."
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        let seed = V(min(1540, max(60, e.point.x)), min(810, max(405, e.point.y)))
        switch e.kind {
        case .down:
            break
        case .drag:
            guard let previous = lastSeed, seed.distance(to: previous) > 115 else { return }
        case .up, .hover:
            lastSeed = nil
            return
        }
        lastSeed = seed
        let next = ((s.items.last?.value ?? -1) + 1).truncatingRemainder(dividingBy: Double(colors.count))
        // Replanting the same patch replaces its flower without evicting a distant one.
        s.items.removeAll { $0.point.distance(to: seed) < 76 }
        s.items.append(Item("moonflower", seed, f.now, next))
        if s.items.count > capacity { s.items.removeFirst(s.items.count - capacity) }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        if !f.playing { lastSeed = nil }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        landscape(p, f)
        bells(p, f, 1)
        bells(p, f, -1)
        var flowers = [
            Flower(V(112, 660), 88, colors[2]),
            Flower(V(398, 560), 112, colors[3]),
            Flower(V(560, 722), 77, colors[0]),
            Flower(V(779, 777), 65, colors[1]),
            Flower(V(1190, 619), 93, colors[2]),
            Flower(V(1410, 735), 106, colors[3])
        ]
        // Wall time keeps the planting alive across sleep and scene switches.
        for item in s.items.suffix(capacity) {
            let growth = ease((f.now - item.born) / 2.4)
            let index = Int(min(Double(colors.count - 1), max(0, item.value)))
            let size = 57 + 14 * sin(item.point.x * 0.03)
            let y = item.point.y + (895 - item.point.y) * (1 - ease(growth * 1.4))
            flowers.append(Flower(V(item.point.x, y), size, colors[index], growth, true))
        }
        flowers.sort { $0.head.y < $1.head.y }
        for flower in flowers { plant(p, f, flower) }
        foreground(p, f)
        for item in s.items.suffix(capacity) {
            let age = max(0, f.now - item.born)
            if age < 1.2 {
                let fade = 1 - ease(age / 1.2)
                for i in -1...1 {
                    let x = item.point.x + Double(i) * (8 + 30 * age)
                    let y = item.point.y - 41 * age + Double(abs(i)) * 12
                    p.oval(x, y, 4 * fade, 7 * fade, 0xffe8a5, fade)
                }
            }
        }
        for flower in flowers { firefly(p, f, flower) }
        for i in 0..<min(3, max(0, s.focus)) { moth(p, f, Double(i)) }
    }

    private func ease(_ value: Double) -> Double {
        let x = min(1, max(0, value))
        return x * x * (3 - 2 * x)
    }

    private func point(_ a: V, _ b: V, _ c: V, _ t: Double) -> V {
        let u = 1 - t
        return a * (u * u) + b * (2 * u * t) + c * (t * t)
    }

    private func curve(_ a: V, _ b: V, _ c: V) -> [V] {
        (0...12).map { point(a, b, c, Double($0) / 12) }
    }

    // Two bowed edges share a tip. Offsetting their controls gives a recurved leaf.
    private func leaf(_ p: Painter, _ a: V, _ tip: V, _ width: Double, _ bend: Double,
                      _ color: UInt32, _ vein: Double = 0) {
        let d = tip - a
        let normal = V(-d.y, d.x) * (1 / max(1, d.length))
        let mid = a + d * 0.41 + normal * bend
        let left = mid + normal * width
        let right = mid - normal * width
        var shape = [a]
        for i in 1...6 { shape.append(point(a, left, tip, Double(i) / 6)) }
        for i in 1...5 { shape.append(point(tip, right, a, Double(i) / 6)) }
        p.poly(shape, color)
        if vein > 0 { p.line(curve(a, mid, tip), 1.5, 0xffefba, vein) }
    }

    private func bells(_ p: Painter, _ f: Frame, _ side: Double) {
        let x = 800 - side * 713
        let sway = 7 * sin(f.t * 0.43 + side)
        let root = V(x + side * 64, 865)
        let bow = V(x - side * 74, 166 + 40 * side)
        let end = V(x + side * 296 + sway, 356 + 26 * side)
        let stem = curve(root, bow, end)
        let green = mix(0x347568, 0x296064, f.night)
        p.line(stem, 6, green)
        p.line(stem, 1.4, 0xe5d79a, 0.8)
        for i in 0..<6 {
            let k = Double(i)
            let base = point(root, bow, end, 0.1 + k * 0.085)
            let dir = i % 2 == 0 ? side : -side
            let tip = V(base.x + dir * (180 - 18 * k), base.y - 56 - k * 11 + sway)
            leaf(p, base, tip, 52 - k * 5, dir * 48, green, 0.6)
        }
        for i in 0..<6 {
            let k = Double(i)
            let base = point(root, bow, end, 0.63 + k * 0.074)
            let r = 19 - k * 1.8
            let drop = V(base.x + sway + side * 6, base.y + r * (3 + 0.6 * sin(k * 4)))
            p.line([base, drop], 1.6, 0xdcc889)
            let tip = V(drop.x + sway, drop.y + r * 1.7)
            let tint = mix(0xe28e82, 0xffd998, k * 0.16)
            p.oval(drop.x, drop.y, r, r * 1.22, tint)
            leaf(p, V(drop.x, drop.y - r), tip, r * 1.24, sway, 0xffdfae)
            p.oval(tip.x, tip.y + 3, 2.5, 4, 0xffefae)
        }
    }

    private func plant(_ p: Painter, _ f: Frame, _ flower: Flower) {
        let x = flower.head.x
        let phase = x * 0.072
        let sway = sin(f.t * 0.61 + phase) * 5
        let head = V(x + sway, flower.head.y)
        let foot = V(x + 71 * sin(phase), 969)
        let mid = V(x + 96 * cos(phase), head.y * 0.54 + 446)
        let green = mix(0x449077, 0x347678, f.night)
        let stem = curve(foot, mid, head)
        p.line(stem, flower.planted ? 4 : 7, green)
        if !flower.planted { p.line(stem, 1.6, 0xdfe3a6, 0.78) }
        let scale = flower.size * ease(flower.growth * 1.8)
        let count = flower.planted ? 2 : 4
        for i in 0..<count {
            let base = point(foot, mid, head, 0.76 - 0.142 * Double(i))
            let side: Double = (i % 2 == 0) == (cos(phase) > 0) ? 1 : -1
            let dx = scale * (1.32 + 0.33 * cos(phase + Double(i)))
            let tip = V(base.x + side * dx, base.y - scale * 0.56 + sway)
            let tone = mix(green, 0x123b4a, Double(i) * 0.19)
            leaf(p, base, tip, scale * 0.53, side * scale * 0.58, tone, 0.48)
        }
        let r = flower.size * ease((flower.growth - 0.18) / 0.82)
        if r < 1 { return }
        let open = ease((f.night - 0.15) * 1.35) * ease((flower.growth - 0.54) / 0.46)
        let tilt = 0.24 * sin(phase) + sway * 0.006
        let center = V(head.x + r * tilt * 0.31, head.y - r * 0.32)
        let shade = mix(0x995176, flower.tint, 0.4)
        // The lower petals fold back to reveal the anthers.
        let fan = flower.planted ? 5 : 7
        for i in 0..<fan {
            let a = 2 * Double(i) / Double(fan - 1) - 1
            let angle = tilt + a * (0.36 + 1.37 * open)
            let length = r * (0.77 + 0.27 * open + 0.06 * cos(5 * a))
            let reach = V(sin(angle) * length, -cos(angle) * length * 0.88)
            let tone = mix(shade, flower.tint, 0.79 - abs(a) * 0.4)
            leaf(p, head, head + reach, r * (0.32 + 0.23 * open), a * r * 0.23, tone, flower.planted ? 0 : 0.57)
        }
        if open > 0.05 {
            let disk = r * open
            p.oval(center.x, center.y, disk * 0.36, disk * 0.19, 0xe79061)
            let spacing = flower.planted ? 2 : 1
            for i in stride(from: 0, through: 4, by: spacing) {
                let k = Double(i - 2)
                let stamen = V(center.x + disk * k * 0.145, center.y - disk * (0.24 + 0.1 * cos(k * 4)))
                p.line([head, stamen], 1.4, 0xffcb7e, open)
                p.oval(stamen.x, stamen.y, disk * 0.036, disk * 0.052, 0xffed98, open)
            }
        }
        for i in 0..<5 {
            let a = Double(i - 2) / 2
            let angle = tilt + a * (0.25 + 1.78 * open)
            let length = r * (0.65 + open * (0.39 * abs(a) - 0.21))
            let reach = V(length * sin(angle), -length * cos(angle) * (1 - 0.48 * open))
            let tone = mix(flower.tint, 0xfff9df, 0.61 - 0.45 * abs(a))
            leaf(p, head, head + reach, r * 0.446, -a * r * 0.21, tone)
        }
        for side in [-1.0, 1.0] {
            let tip = V(head.x + side * r * 0.43, head.y - r * (0.32 - open * 0.32))
            leaf(p, V(head.x, head.y + 6), tip, 0.18 * r, side * r * 0.14, green, flower.planted ? 0 : 0.4)
        }
    }

    private func foreground(_ p: Painter, _ f: Frame) {
        let dark = mix(0x103939, 0x0b192e, f.night)
        for i in 0..<12 {
            let k = Double(i)
            let x = k * 145
            let side = cos(3 * k) > 0 ? 1.0 : -1.0
            let foot = V(x, 1012)
            let wind = 5 * sin(f.t * 0.51 + k)
            let top = V(x + 117 * side + wind, 788 + 56 * sin(k * 5.8))
            let mid = V(x + 33 * side, top.y + 34)
            let color = mix(dark, mix(0x448a64, 0x205458, f.night), 0.53 + 0.46 * sin(k * 4))
            p.line(curve(foot, mid, top), 3.5, color)
            var tendril = [top]
            for j in 1...23 {
                let turn = Double(j) * 0.32
                let radius = 27 - 3.25 * turn
                let dx = 27 - radius * cos(turn)
                tendril.append(V(top.x + side * dx, top.y - radius * sin(turn)))
            }
            p.line(tendril, 2, 0xc2c488, 0.65)
            p.oval(top.x + 27 * side, top.y, 3, 3, 0xffd693, 0.85)
            for j in 0..<7 {
                let t = 0.18 + Double(j) * 0.115
                let base = point(foot, mid, top, t)
                let dir = j % 2 == 0 ? side : -side
                let tip = V(base.x + dir * (98 - 56 * t), base.y - 46 + 32 * dir * side)
                leaf(p, base, tip, 38 - 23 * t, -23 * dir, color)
            }
            p.oval(x, 1000, 151, 95 + 34 * cos(k * 2), dark)
        }
    }

    private func firefly(_ p: Painter, _ f: Frame, _ flower: Flower) {
        let glow = ease((f.night - 0.4) * 2) * ease((flower.growth - 0.65) / 0.35)
        if glow <= 0 { return }
        let phase = flower.head.x * 0.182
        let t = f.t * (0.51 + 0.11 * cos(phase)) + phase
        let r = flower.size
        let x = flower.head.x + (r + 35) * sin(t) + 17 * cos(3.1 * t)
        let y = flower.head.y - r - 46 + 47 * sin(t * 1.75) - (1 - glow) * 104
        let pulse = glow * (0.71 + 0.29 * cos(t * 4.3))
        p.oval(x, y, 26, 26, 0xf6ea6c, pulse * 0.07)
        p.oval(x, y, 13, 13, 0xffec78, pulse * 0.18)
        p.oval(x, y, 6, 6, 0xffde65, pulse * 0.39)
        p.oval(x, y, 3.1, 3.1, 0xffffbb, pulse)
    }

    private func moth(_ p: Painter, _ f: Frame, _ index: Double) {
        let t = f.t * 0.56 + index * 9.4
        let x = 647 + 321 * index + 96 * sin(t)
        let y = 470 + 71 * index + 35 * cos(1.54 * t) + 13 * sin(3 * t)
        let spread = 17 + 9 * sin(13 * t)
        for side in [-1.0, 1.0] {
            let dx = side * spread
            leaf(p, V(x, y), V(x + dx * 0.72, y + 15), 14, side * 3, 0xe99453)
            leaf(p, V(x, y), V(x + dx, y - 18), 19, side * 5, 0xffd379)
            p.oval(x + dx * 0.65, y - 9, 2.7, 3, 0xfff8d1)
        }
        p.line([V(x, y - 6), V(x, y + 10)], 3.5, 0x895361)
    }

    private func landscape(_ p: Painter, _ f: Frame) {
        let n = f.night
        p.gradient(mix(0x70a6ad, 0x111933, n), mix(0xffd6a0, 0x947497, n))
        let light = mix(0xffebbb, 0xffefd4, n)
        let moon = V(964, 312)
        for i in 0..<22 {
            let k = Double(i)
            let x = 800 + 750 * sin(k * 34.11)
            let y = 235 + 154 * sin(k * 2.07)
            let r = 1.2 + 0.55 * cos(k)
            p.oval(x, y, r, r, light, n * (0.58 + 0.22 * sin(f.t + k)))
        }
        for i in 0..<10 {
            let r = 117 + Double(i * i) * 3.5
            p.oval(moon.x, moon.y, r, r, light, 0.038)
        }
        p.oval(moon.x, moon.y, 108, 108, light)
        p.oval(961, 307, 103, 102, 0xfffcee, 0.38)
        p.oval(1007, 342, 30, 25, 0xd99a97, 0.12 * n)
        p.oval(974, 363, 10, 9, 0xd99a97, 0.12 * n)
        for i in 0..<7 {
            let k = Double(i)
            let x = 805 + 520 * cos(4 * k) + 31 * sin(f.t * 0.026 + k)
            let y = 376 + 54 * sin(k * 4.6)
            p.oval(x, y, 115 + 72 * cos(k), 3 + 6 * abs(sin(k)), light, 0.13)
        }

        // Mist in the gaps between ridges, then a break in the trees for the inlet.
        for i in 0..<3 {
            let k = Double(i)
            var ridge = [V(0, 551)]
            for j in 0...80 {
                let x = Double(j * 20)
                let fall = abs(x - 945) * (0.15 - k * 0.036)
                let y = 474 + k * 38 - fall + 25 * sin(x * 0.009 + k * 4)
                ridge.append(V(x, y + 7 * cos(x * 0.022 + k)))
            }
            ridge.append(V(1600, 551))
            let sky = mix(0xc3c5aa, 0x877691, n)
            p.poly(ridge, mix(sky, mix(0x44878a, 0x303960, n), k * 0.46))
        }
        p.rect(0, 549, 1600, 300, mix(0x93bbb1, 0x484e76, n))
        for i in 0..<19 {
            let k = Double(i)
            let x = moon.x + (16 + 4 * k) * sin(k * 4 + 0.42 * f.t)
            let y = 551 + k * 3 + 0.28 * k * k
            p.oval(x, y, 32 + 22 * sin(k * 9 + f.t * 0.35), 1.7, light, 0.42 - k * 0.017)
        }
        for i in 0..<36 {
            let x = 46 * Double(i) + 12 * cos(Double(i))
            let edge = abs(x - 950)
            if edge < 190 { continue }
            let y = 633 - edge * 0.104
            let h = (110 + 62 * sin(x)) * min(1, (edge - 150) / 290)
            let c = mix(0x387778, 0x263654, n)
            leaf(p, V(x, y + 24), V(x + 8, y - h), 54, 8, c)
        }
        for i in 0..<3 {
            let k = Double(i)
            var bank = [V(0, 1000)]
            for j in 0...100 {
                let x = Double(j * 16)
                let y = 643 + k * 58 - abs(x - 954) * 0.16
                let ripple = 17 * sin(x * 0.017 + k) + 6 * sin(x * 0.082)
                bank.append(V(x, y + ripple + 6 * cos(x * 0.22)))
            }
            bank.append(V(1600, 1000))
            let far = mix(0x397673, 0x263854, n)
            p.poly(bank, mix(far, mix(0x174c49, 0x0e2035, n), k * 0.5))
        }
    }
}
