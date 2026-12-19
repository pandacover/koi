import Foundation

public struct Ocean: Scene {
    public init() {}

    public var hint: String {
        "Click or drag to guide the jellyfish to pulsing lights. Visit a friend again to make it glow."
    }

    private enum Friend: String, CaseIterable {
        case whaleShark, ray, squid, angler, seahorse

        var home: V {
            switch self {
            case .whaleShark: return V(450, 290)
            case .ray: return V(1140, 305)
            case .squid: return V(340, 565)
            case .angler: return V(1240, 602)
            case .seahorse: return V(927, 735)
            }
        }

        var light: UInt32 {
            switch self {
            case .whaleShark: return 0x75DBFF
            case .ray: return 0x98AFFF
            case .squid: return 0xFF91BF
            case .angler: return 0x88FBD0
            case .seahorse: return 0xFFBE83
            }
        }

        var radius: Double {
            switch self {
            case .whaleShark: return 140
            case .ray: return 120
            default: return 82
            }
        }

        func position(_ t: Double) -> V {
            let phase = home.x * 0.02
            return home + V(0.36 * radius * sin(t * 0.26 + phase), 17 * cos(t * 0.54 + phase))
        }
    }

    private var bell = V(765, 440)
    private var velocity = V(0, 0)
    private var destination: V?
    private var touchTime = -100.0
    private var visits: [Friend: Double] = [:]
    private var greeted = Set<Friend>()
    private var spine = (0...20).map { V(765, 440 + 11 * Double($0)) }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        guard f.playing else { return }
        switch e.kind {
        case .down:
            greeted.removeAll()
        case .drag:
            break
        case .up, .hover:
            return
        }
        destination = V(min(1420, max(180, e.point.x)), min(810, max(190, e.point.y)))
        touchTime = f.t
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        let t = f.t
        if !f.playing || t - touchTime > 9 { destination = nil }
        let idle = V(760 + 99 * sin(t * 0.13), 426 + 40 * sin(t * 0.22))
        let goal = destination ?? idle
        let delta = goal + V(0, 9 * sin(2.25 * t)) - bell
        let speed = destination == nil ? 90.0 : 430.0
        let desired = delta * min(4, speed / max(1, delta.length))
        velocity = velocity + (desired - velocity) * (1 - exp(-9 * dt))
        bell = bell + velocity * dt

        // Follow the bell with a buoyant chain so the ribbons trail behind each turn.
        spine[0] = bell
        for i in 1..<spine.count {
            let parent = spine[i - 1]
            let drift = V(2.5 * sin(1.4 * t - Double(i) * 0.22), 11)
            let offset = spine[i] - parent
            let link = offset + (drift - offset) * (1 - exp(-4 * dt))
            spine[i] = parent + link * (11 / max(7, link.length))
        }

        guard let target = destination else { return }
        for friend in Friend.allCases {
            let distance = bell.distance(to: friend.position(t))
            if distance > friend.radius + 60 { greeted.remove(friend) }
            if distance < friend.radius && greeted.insert(friend).inserted {
                s.values[friend.rawValue] = 1
                visits[friend] = t
            }
        }
        // Drift back out of the way once the player reaches a light.
        if bell.distance(to: target) < 30 && t - touchTime > 0.3 {
            destination = nil
        }
    }

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        water(p, f)
        reef(p, f, s.focus)
        for friend in Friend.allCases {
            let point = friend.position(f.t)
            let elapsed = max(0, f.t - (visits[friend] ?? -100))
            let found = s.values[friend.rawValue] == 1
            let pulse = 0.5 + 0.5 * sin(f.t * 2.1 + friend.home.x)
            let flash = max(0, 1 - elapsed / 2.5)
            let lift = found ? 48 * sin(4 * elapsed) * flash : 0
            let side = friend.home.x < 800 ? -1.0 : 1.0
            let swim = 106 * side * sin(.pi * flash)
            let center = point + V(swim, -lift)
            if found {
                glow(p, center, friend.radius * 1.4, friend.light, 0.06 + flash * 0.17)
            }
            creature(p, friend, center, f.t, found)
            if !found {
                glow(p, point, 32 + 30 * pulse, friend.light, 0.26 + 0.2 * pulse)
                star(p, point, 6 + pulse * 5, friend.light)
                for j in 0..<3 {
                    let a = Double(j) * 2.094 + f.t
                    let q = point + V(cos(a) * 29, sin(a) * 21)
                    p.oval(q.x, q.y, 1.6, 1.6, friend.light, 0.72)
                }
            } else if flash > 0 {
                for j in 0..<14 {
                    let a = Double(j) * 2.4
                    let r = (1 - flash * flash) * (68 + 7 * Double(j))
                    let q = point + V(r * cos(a), r * sin(a) - elapsed * 28)
                    p.oval(q.x, q.y, 3 * flash, 3 * flash, friend.light, flash)
                }
            }
        }
        if let goal = destination, goal.distance(to: bell) > 70 {
            glow(p, goal, 28, 0x99FAFF, 0.28)
            p.oval(goal.x, goal.y, 3, 3, 0xD6FFFF, 0.9)
        }
        jellyfish(p, f.t)
    }

    private func glow(_ p: Painter, _ c: V, _ radius: Double, _ color: UInt32, _ strength: Double) {
        for i in 1...8 {
            let r = radius * Double(9 - i) / 8
            p.oval(c.x, c.y, r, r, color, strength * Double(i) / 36)
        }
    }

    private func star(_ p: Painter, _ c: V, _ size: Double, _ color: UInt32) {
        let x = V(size * 0.72, 0)
        let y = V(0, size)
        p.poly([c - y, c + x * 0.21, c + y, c - x * 0.21], color)
        p.poly([c - x, c - y * 0.19, c + x, c + y * 0.19], 0xE8FFFF)
        p.oval(c.x, c.y, 2.5, 2.5, 0xFFFFFF)
    }

    private func water(_ p: Painter, _ f: Frame) {
        let t = f.t
        let top = mix(0x12617A, 0x102747, f.night)
        let bottom = mix(0x080F2A, 0x06091E, f.night)
        p.gradient(top, bottom)

        // Shafts widen and dissolve before they reach the seabed.
        for (i, width) in [42.0, 128, 17, 62, 203, 28, 84, 38].enumerated() {
            let phase = Double(i) * 4.3
            let x = 315 + Double(i) * 165 + 28 * sin(t * 0.14 + phase)
            let depth = 600 + 167 * cos(phase)
            func edge(_ k: Double, _ side: Double) -> V {
                let spread = width * (0.5 + 0.54 * k)
                return V(x - k * depth * 0.48 + side * spread, k * depth)
            }
            for j in 0..<8 {
                let a = Double(j) / 8
                let b = a + 0.125
                let alpha = (0.044 + 0.015 * sin(phase + t * 0.3)) * (1 - a)
                p.poly([edge(a, -1), edge(a, 1), edge(b, 1), edge(b, -1)],
                       0x88E8ED, alpha * (1 - 0.55 * f.night))
            }
        }

        for i in 0..<17 {
            let n = Double(i)
            let x = (n * 39 + t * 14).truncatingRemainder(dividingBy: 1940) - 150
            let y = 395 + 51 * sin(n * 2.8 + t * 0.45) + 56 * sin(x * 0.007)
            let r = 8 + 4 * cos(n * 4)
            p.oval(x, y, r, r * 0.29, 0x03182F, 0.35)
            let tail = x - r * (1.23 + 0.22 * sin(t * 4 + n))
            p.poly([V(x - 0.65 * r, y), V(tail, y + r * 0.4), V(tail, y - r * 0.4)], 0x03182F, 0.35)
        }

        for i in 0..<93 {
            let n = Double(i)
            let r = 0.8 + 1.45 * pow(sin(n * 2.9), 4)
            let x = 800 + 805 * sin(n * 57.1) + 14 * cos(t * 0.3 + n)
            let height = n * 137.4 + t * (4 + r * 2)
            let y = 1020 - height.truncatingRemainder(dividingBy: 1040)
            let alpha = 0.33 + 0.2 * sin(t + n * 4)
            if i % 6 == 0 { p.oval(x, y, r * 4, r * 4, 0x55EDEC, alpha * 0.15) }
            p.oval(x, y, r, r, 0x9AF7F7, alpha)
        }
    }

    private func reef(_ p: Painter, _ f: Frame, _ focus: Int) {
        let t = f.t
        let far = mix(0x0D324C, 0x0C1B35, f.night)
        let middle = mix(0x0B233D, 0x0A142E, f.night)
        for layer in 0...2 {
            let n = Double(layer)
            let color: UInt32 = [far, middle, 0x070E23][layer]
            var points = [V(-10, 1010)]
            for i in 0...81 {
                let x = 20 * Double(i) - 10
                let edge = pow(abs(x - 800) / 800, 3)
                let wave = 31 * sin(x * 0.017 + n) + 13 * cos(x * 0.061 + 6 * n)
                let y = 814 + 74 * n - (520 - 140 * n) * edge + wave
                points.append(V(x, y))
            }
            points.append(V(1610, 1010))
            p.poly(points, color)
            if layer == 2 { break }
            for i in stride(from: 2, to: 79, by: 6) {
                let q = points[i]
                p.poly([q, points[i + 1], points[i + 2], q + V(-29, 167), q + V(-12, 43)],
                       0x277289, 0.12)
            }
            p.line(Array(points.dropFirst().dropLast()), 2, 0x33869C, 0.18)
        }

        for (i, base) in [V(30, 790), V(225, 886), V(510, 956), V(1125, 966),
                          V(1400, 895), V(1580, 775)].enumerated() {
            for j in -3...3 {
                let phase = Double(i * 8 + j)
                let h = (128 + 71 * sin(phase * 5)) * (i == 0 || i == 5 ? 1.6 : 0.9)
                var left: [V] = []
                var right: [V] = []
                for k in 0...12 {
                    let u = Double(k) / 12
                    let lean = Double(j) * 31 + 23 * sin(phase + t * 0.33 - u * 4)
                    let w = 11 * sin(u * .pi)
                    let c = base + V(lean * u, -h * u)
                    left.append(c - V(w, 0))
                    right.append(c + V(w, 0))
                }
                p.poly(left + right.reversed(), j % 2 == 0 ? 0x14516A : 0x103452, 0.81)
                p.line(left, 1.4, 0x59C4CF, 0.19)
            }
        }

        let corals: [(V, UInt32)] = [
            (V(135, 815), 0xF57CBA), (V(1320, 900), 0x967DE3), (V(455, 939), 0x47D9D7)
        ]
        for (base, tint) in corals {
            for j in -2...2 {
                let d = Double(j)
                let stem = base + V(32 * d, -110 + 14 * d * d)
                let branch = base + V(12 * d, -34)
                p.line([base, branch, stem], 6, mix(tint, 0x121733, 0.6))
                for k in -1...1 {
                    let a = Double(k)
                    let q = stem + V(a * 23 + 4 * sin(t + d), -35 - 12 * cos(d + a))
                    p.line([stem, V(q.x, q.y + 13), q], 3, tint, 0.54)
                    p.oval(q.x, q.y, 7, 7, tint, 0.14)
                    p.oval(q.x, q.y, 2.5, 3.5, tint, 0.73 + 0.2 * sin(t + a + d))
                }
            }
        }

        // Each completed session sends up a new phosphorescent sea pen.
        for i in 0..<min(10, max(0, focus)) {
            let n = Double(i)
            let x = i % 2 == 0 ? 284 + 43 * n : 1300 - 43 * n
            let y = 820 - 66 * abs(cos(n * 3.8))
            let color: UInt32 = i % 2 == 0 ? 0x6BFCE1 : 0xFF9DCA
            let tip = V(x + sin(t + n) * 6, y)
            p.line([V(x, 966), V(x - 10, y + 59), tip], 3, color, 0.42)
            for j in 1...4 {
                let c = tip + V(-2 * Double(j), 9 * Double(j))
                p.line([c + V(-9, -10), c, c + V(11, -8)], 3, color, 0.65)
            }
            p.oval(tip.x, y, 20, 20, color, 0.09)
            p.oval(tip.x, y, 4, 6, color)
        }
    }

    private func creature(_ p: Painter, _ friend: Friend, _ center: V, _ t: Double, _ found: Bool) {
        let light = friend.light
        let shade: UInt32 = found ? mix(light, 0x131635, 0.62) : 0x061931
        let alpha = found ? 1.0 : 0.48
        func v(_ x: Double, _ y: Double) -> V { center + V(x, y) }
        func eye(_ x: Double, _ y: Double, _ r: Double) {
            p.oval(center.x + x, center.y + y, r, r, 0x08102A)
            p.oval(center.x + x - r * 0.26, center.y + y - r * 0.33, r * 0.32, r * 0.32, 0xDEFFFF)
        }
        let sway = sin(t * 1.9)
        switch friend {
        case .whaleShark:
            let tail = 17 * sin(t * 1.2)
            let outline = [v(-89, tail), v(-47, -21), v(-65, -55), v(-40, -47),
                           v(-16, -28), v(44, -30), v(87, -21), v(109, -8),
                           v(106, 8), v(79, 22), v(17, 30), v(-51, 16), v(-89, tail + 8),
                           v(-132, tail + 42), v(-108, tail), v(-126, tail - 54)]
            p.poly(outline, shade, alpha)
            guard found else { return }
            p.poly([v(-54, 10), v(16, 21), v(80, 14), v(106, 5), v(79, 22), v(17, 30)], light, 0.63)
            p.poly([v(24, 9), v(-34, 53 + sway * 6), v(-18, 17)], shade)
            p.line(Array(outline[4...7]), 2, light, 0.82)
            for i in 0..<19 {
                let x = -53 + Double(i) * 7
                let y = -7 + 9 * sin(Double(i) * 2.3)
                p.oval(center.x + x, center.y + y, 2.6, 2, light, 0.78)
            }
            eye(83, -4, 4)
        case .ray:
            let wing = 34 * sin(t * 1.45)
            p.line([v(12, 13), v(58, 43), v(117, 55 + wing * 0.4), v(157, 78 + wing)], 2, shade, alpha)
            let wings = [v(-56, -19), v(-84, -35), v(-65, -6), v(-85, 11),
                         v(-55, 6), v(-32, 32), v(-4, 71), v(46, 93 + wing),
                         v(19, 40), v(49, 9), v(61, -26), v(103, -79 + wing),
                         v(29, -48), v(-23, -31)]
            p.poly(wings, shade, alpha)
            guard found else { return }
            p.line(Array(wings[4...7]), 3, light, 0.75)
            p.line([wings[11], wings[12], wings[13], wings[0]], 3, light, 0.75)
            p.poly([v(-53, -12), v(-18, -21), v(41, 8), v(-14, 8)], light, 0.28)
            for i in 0..<8 {
                let y = Double(i) * 11 - 42
                let x = -21 + abs(y) * 0.93
                p.oval(center.x + x, center.y + y, 2.7, 2.7, light, 0.82)
            }
            eye(-51, -10, 4)
        case .squid:
            for j in -3...3 {
                let d = Double(j)
                let tip = v(11 * d + 11 * sin(t * 2 + d), 83 + 15 * cos(d * 3))
                let arm = [v(5 * d, 13), v(8 * d, 37), v(10 * d + sway * 7, 58), tip]
                p.line(arm, 4, shade, alpha)
                if found { p.line(arm, 1.4, light) }
            }
            p.poly([v(0, -82), v(-41, -28), v(0, -35), v(41, -28)], shade, alpha)
            p.oval(center.x, center.y - 17, 26, 53, shade, alpha)
            guard found else { return }
            p.oval(center.x, center.y - 28, 19, 36, light, 0.43)
            p.line([v(-14, -42), v(-8, -56), v(0, -62)], 3, 0xFFE1EB, 0.8)
            eye(-13, 10, 7)
            eye(13, 10, 7)
        case .angler:
            let fin = 68 + 6 * sway
            p.poly([v(26, 6), v(fin, -24), v(fin - 6, 8), v(fin, 33)], shade, alpha)
            p.oval(center.x, center.y, 50, 42, shade, alpha)
            let lure = v(-68 + 7 * sway, -41)
            p.line([v(0, -37), v(-13, -66), v(-40, -73), v(-61, -65), lure], 2, shade, alpha)
            guard found else { return }
            p.oval(center.x, center.y + 18, 34, 17, light, 0.24)
            p.line([v(-47, 11), v(-35, 15), v(-21, 12)], 2, 0x092B3B)
            eye(-26, -7, 10)
            glow(p, lure, 31, light, 0.52)
            p.oval(lure.x, lure.y, 5, 5, 0xE1FFF5)
            for j in 0..<5 {
                p.oval(center.x + Double(j) * 8, center.y - 11 + Double(j), 2, 2, light)
            }
        case .seahorse:
            let curl = [v(-9, 1), v(8, 31), v(13, 49), v(2, 62), v(-14, 60),
                        v(-21, 49), v(-14, 40), v(-7, 46)]
            p.line(curl, 7, shade, alpha)
            p.poly([v(-9, -24), v(-32 - 6 * sway, -13), v(-15, 16)], shade, alpha)
            p.line([v(1, -45), v(-12, -29), v(-9, -10), v(1, 5)], 17, shade, alpha)
            p.oval(center.x, center.y, 15, 24, shade, alpha)
            p.oval(center.x + 4, center.y - 43, 17, 15, shade, alpha)
            p.line([v(14, -41), v(36, -34)], 9, shade, alpha)
            guard found else { return }
            p.line(curl, 2, light)
            p.oval(center.x + 4, center.y, 9, 18, light, 0.58)
            p.line([v(-10, -53), v(-13, -66), v(-3, -59), v(5, -66), v(9, -56)], 3, light)
            eye(9, -47, 4)
        }
    }

    private func jellyfish(_ p: Painter, _ t: Double) {
        let pulse = sin(t * 2.25)
        let radius = 89 + 8 * pulse
        let height = 83 - 6 * pulse
        let tilt = velocity.x * 0.0007
        let ice: UInt32 = 0xADFFFE
        let pink: UInt32 = 0xFFB2EC
        func local(_ x: Double, _ y: Double) -> V {
            bell + V(x - tilt * y, y + tilt * x)
        }
        glow(p, bell, 252 + 12 * pulse, 0x27CAE7, 0.25)
        glow(p, bell, 135, 0x4BEAFA, 0.33)
        p.oval(bell.x, bell.y + 10, radius, 24, 0x545CC7, 0.48)

        // Thin marginal tentacles surround the four broader, folded oral arms.
        for i in -6...6 {
            let n = Double(i)
            let root = n * radius * 0.146
            let color = i % 3 == 0 ? pink : ice
            var thread: [V] = []
            for j in 0...(20 - abs(i) % 5) {
                let u = Double(j) / 20
                let wave = sin(9 * u - t * 1.6 + n) * 16 * u
                let x = root * (1 - 0.32 * u) + wave
                thread.append(spine[j] + V(x, 6 + tilt * root + 13 * cos(n) * u))
            }
            p.line(thread, 5, color, 0.08)
            p.line(thread, 1.25, color, 0.69)
            if let tip = thread.last { p.oval(tip.x, tip.y, 2, 2, color, 0.84) }
        }
        for i in 0..<4 {
            let n = Double(i) - 1.5
            let color = i % 2 == 0 ? pink : ice
            var left: [V] = []
            var right: [V] = []
            let count = 34 - Int(abs(n) * 7)
            for j in 0...count {
                let u = Double(j) / Double(count)
                let k = j / 2
                let c = (spine[k] + spine[k + j % 2]) * 0.5
                let phase = 15 * u - 2 * t + n
                let center = c + V(20 * n + 10 * sin(phase * 0.56), 8)
                let w = (9 + 6 * cos(phase)) * (1 - u * u)
                left.append(center - V(w, 0))
                right.append(center + V(w, 2 * sin(phase)))
            }
            p.poly(left + right.reversed(), color, 0.32)
            p.line(left, 2, color, 0.72)
            p.line(right, 1.3, color, 0.51)
        }

        func arc(_ scale: Double) -> [V] {
            (0...48).map { i in
                let a = Double(i) * (.pi / 48)
                return local(-radius * cos(a) * scale, 9 - height * sin(a) * scale)
            }
        }
        let dome = arc(1)
        var fringe: [V] = []
        for i in 0...96 {
            let x = Double(i) / 48 - 1
            let y = 9 + 16 * (1 - x * x) + 7 * abs(sin(x * .pi * 6))
            fringe.append(local(x * radius, y))
        }
        p.poly(dome + fringe.reversed(), 0x4AAFE2, 0.66)
        for i in 1...9 {
            let u = Double(i) * 0.1
            p.poly(arc(1 - 0.58 * u), mix(0x6CFFFF, 0xC778FF, u), 0.1)
        }
        glow(p, local(0, -6), 61, pink, 0.55)
        for i in 0..<4 {
            let a = Double(i) * .pi / 2 + t * 0.22
            var lobe: [V] = []
            for j in 0...24 {
                let b = Double(j) * .pi / 12
                let x = 16 + 13 * cos(b)
                let y = 9 * sin(b)
                lobe.append(local(x * cos(a) - y * sin(a), (x * sin(a) + y * cos(a)) * 0.73 - 5))
            }
            p.poly(lobe, pink, 0.37)
            p.line(lobe, 2.5, 0xFFE0F7, 0.88)
        }
        for i in -4...4 {
            let n = Double(i) / 5
            var rib: [V] = []
            for j in 0...16 {
                let a = Double(j) * .pi / 32
                let x = radius * n * sin(a)
                let y = 9 - height * cos(a) + 16 * (1 - n * n) * sin(a)
                rib.append(local(x, y))
            }
            p.line(rib, 1.4, ice, 0.35)
        }
        for i in 1..<32 {
            let x = Double(i) / 16 - 1
            let a = sqrt(1 - x * x)
            let y = 9 - height * a * (0.77 + 0.15 * sin(Double(i) * 8))
            let q = local(x * radius, y)
            let r = 1.1 + Double(i % 4) * 0.48
            p.oval(q.x, q.y, r, r, 0xD6FFFC, 0.82)
        }
        p.line(dome, 9, ice, 0.15)
        p.line(dome, 2.6, ice, 0.95)
        p.line(Array(arc(0.94)[10...18]), 4, 0xEDFFFF, 0.79)
        p.line(fringe, 10, pink, 0.24)
        p.line(fringe, 3, 0xFFE0FF)
        for i in stride(from: 4, through: 92, by: 8) {
            let q = fringe[i]
            p.oval(q.x, q.y, 3, 3, 0xFFFFFF, 0.93)
        }
    }
}
