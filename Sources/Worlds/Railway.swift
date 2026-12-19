import Foundation

public struct Railway: Scene {
    public init() {}

    public var hint: String {
        "Click a red sign to switch tracks, or pick a branch directly. Visit all four stations to raise their flags."
    }

    // A half-lap starts at a switch. The two trains run half a lap apart,
    // so even a long stop at a station leaves plenty of room behind it.
    private static let straight = 720.0
    private static let half = 1220.0
    private static let stop = 392.0
    private static let keys = ["lakeSwitch", "meadowSwitch"]
    private static let flags = ["lake", "orchard", "mill", "pasture"]
    private static let signs = [V(390, 435), V(1210, 763)]
    private static let roofs: [UInt32] = [0xbd5b42, 0x437a78, 0xb57939, 0x536685]

    private var phase = 1030.0
    private var reversed = false
    private var dwell = 0.0
    private var committed = [false, false]
    private var switched = [0.0, 0.0]

    private func outer(_ side: Int, _ s: ProgressState) -> Bool {
        (s.values[Self.keys[side]] ?? (side == 0 ? 1 : 0)) > 0
    }

    // Mirroring around the centre of the island gives the return journey.
    private static func track(_ side: Int, _ distance: Double, _ outside: Bool) -> V {
        let point: V
        if distance < 0 {
            return track(1 - side, distance + half, false)
        } else if distance < straight {
            let ramp = min(1, min(distance, straight - distance) / 265)
            let rise = ramp * ramp * (3 - 2 * ramp)
            point = V(440 + distance, 490 + (outside ? -105 : 48) * rise)
        } else {
            let a = Double.pi * (distance - straight) / (half - straight)
            point = V(1160 + 200 * sin(a), 599 - 109 * cos(a))
        }
        return side == 0 ? point : V(1600 - point.x, 1198 - point.y)
    }

    public mutating func input(_ e: Touch, _ f: Frame, _ s: inout ProgressState) {
        guard e.kind == .down else { return }
        for side in 0...1 {
            let fork = Self.track(side, 0, false)
            let toggle = e.point.distance(to: Self.signs[side]) < 47 || e.point.distance(to: fork) < 45
            let x = side == 0 ? e.point.x - 440 : 1160 - e.point.x
            let next: Bool
            if toggle {
                next = !outer(side, s)
            } else {
                guard x > 25, x < Self.straight - 35 else { continue }
                let a = Self.track(side, x, true)
                let b = Self.track(side, x, false)
                let da = abs(e.point.y - a.y)
                let db = abs(e.point.y - b.y)
                guard min(da, db) <= 36 else { continue }
                next = da < db
            }
            s.values[Self.keys[side]] = next ? 1 : 0
            switched[side] = 0.65
            return
        }
    }

    public mutating func step(_ dt: Double, _ f: Frame, _ s: inout ProgressState) {
        for side in 0...1 {
            switched[side] = max(0, switched[side] - dt)
        }
        if dwell > 0 {
            dwell = max(0, dwell - dt)
            return
        }
        let before = phase
        let pace = min(1, sqrt(abs(phase - Self.stop) / 65) + 0.12)
        phase += dt * 72 * pace
        if phase >= Self.half {
            phase -= Self.half
            reversed.toggle()
            for side in 0...1 { committed[side] = outer(side, s) }
        } else if before < Self.stop && phase >= Self.stop {
            phase = Self.stop
            dwell = 2.4
            for side in 0...1 {
                let station = side * 2 + (committed[side] ? 0 : 1)
                s.values[Self.flags[station]] = 1
            }
        }
    }

    private struct Road {
        let side: Int
        let branch: Bool?
        let path: [V]
        let sleepers: [[V]]

        init(_ side: Int, _ branch: Bool?) {
            self.side = side
            self.branch = branch
            let start = branch == nil ? Railway.straight : 0
            let end = branch == nil ? Railway.half : Railway.straight
            let count = branch == nil ? 32 : 44
            let stride = (end - start) / Double(count)
            var line: [V] = []
            var ties: [[V]] = []
            for i in 0...count {
                let d = start + Double(i) * stride
                let at = Railway.track(side, d, branch ?? false)
                line.append(at)
                if i < count {
                    let tangent = Railway.track(side, d + 1, branch ?? false) - at
                    let cross = V(-tangent.y, tangent.x) * (10 / tangent.length)
                    ties.append([at - cross, at + cross])
                }
            }
            path = line
            sleepers = ties
        }
    }

    private static let roads = [
        Road(0, nil), Road(0, true), Road(0, false),
        Road(1, nil), Road(1, true), Road(1, false)
    ]

    public func draw(_ p: Painter, _ f: Frame, _ s: ProgressState) {
        let night = f.night
        let snow = f.weather == .snow
        func ink(_ c: UInt32) -> UInt32 { mix(c, 0x102540, night * 0.72) }
        func grass(_ c: UInt32) -> UInt32 { ink(snow ? mix(c, 0xe7eee9, 0.83) : c) }
        landscape(p, f, ink, grass)
        trees(p, f, s, ink, false)

        for id in 0..<4 {
            let at = Self.track(id / 2, 360, id % 2 == 0)
            station(p, f, at, id, (s.values[Self.flags[id]] ?? 0) > 0, ink)
        }
        // Timber decks follow the slope of the four stream crossings.
        for side in 0...1 {
            for outside in [true, false] {
                let centre = side == 0 ? 584.0 : 136.0
                var deck: [V] = []
                for i in -4...4 {
                    deck.append(Self.track(side, centre + Double(i) * 13, outside))
                }
                p.line(deck.map { $0 + V(0, 7) }, 38, ink(0x345253), 0.56)
                p.line(deck, 38, ink(0x765547))
                p.line(deck, 33, ink(0xc89a6a))
            }
        }
        for road in Self.roads {
            p.line(road.path, 24, ink(0x646044), 0.32)
            p.line(road.path, 21, ink(0xc7ae89))
        }
        for road in Self.roads {
            for tie in road.sleepers { p.line(tie, 4.5, ink(0x88654e)) }
        }
        // Paint the selected rails last, uninterrupted over the switch blades.
        for active in [false, true] {
            for road in Self.roads {
                let selected = road.branch == nil || road.branch == outer(road.side, s)
                guard selected == active else { continue }
                p.line(road.path, 15, ink(0x474645))
                p.line(road.path, 12.5, ink(active ? 0xf3dfad : 0xbab6a7))
                p.line(road.path, 9, ink(0x695950))
            }
        }
        for side in 0...1 {
            signal(p, side, outer(side, s), ink)
            train(p, f, side, ink)
        }
        trees(p, f, s, ink, true)
    }

    private func signal(_ p: Painter, _ side: Int, _ outside: Bool, _ ink: (UInt32) -> UInt32) {
        let c = Self.signs[side]
        let sign = side == 0 ? 1.0 : -1.0
        let d = V(sign * 0.8, sign * (outside ? -0.6 : 0.6))
        let n = V(-d.y, d.x)
        let foot = c + V(0, 36)
        p.oval(foot.x + 4, foot.y, 14, 5, ink(0x404226), 0.36)
        p.line([foot, c], 8, ink(0x4b473e))
        p.line([foot - V(0, 4), c], 4, ink(0xf8db9e))
        if switched[side] > 0 {
            let pulse = switched[side] / 0.65
            p.oval(c.x, c.y, 56 - 30 * pulse, 56 - 30 * pulse, 0xffe496, pulse * 0.72)
        }
        p.oval(c.x, c.y + 2, 24, 24, ink(0x5e4439))
        p.oval(c.x, c.y, 22, 22, 0xffe6b2)
        p.oval(c.x, c.y, 19, 19, 0xc84932)
        let tip = c + d * 12
        p.line([c - d * 11, tip], 4.5, 0xfff3ce)
        p.line([c + n * 10, tip, c - n * 10], 4.5, 0xfff3ce)
        let light = Self.track(side, 108, outside)
        p.oval(light.x, light.y, 14, 14, 0xffcd55, 0.38)
        p.oval(light.x, light.y, 6, 6, 0xffea91)
    }

    private func landscape(_ p: Painter, _ f: Frame, _ ink: (UInt32) -> UInt32,
                           _ grass: (UInt32) -> UInt32) {
        p.gradient(mix(0x96c9cf, 0x142441, f.night), mix(0xffe1af, 0x664d67, f.night))
        let sun = mix(0xffedb8, 0xfff9dd, f.night)
        p.oval(1085, 164, 111, 111, sun, 0.10)
        p.oval(1085, 164, 75, 75, sun, 0.17)
        p.oval(1085, 164, 44, 44, sun)
        for i in 0..<5 {
            let x = Double(i * 359) + 62 * sin(f.t * 0.03 + Double(i))
            let y = Double(94 + i * 63 % 111)
            p.oval(x, y, 124, 9, ink(0xfff5d9), 0.51)
            p.oval(x + 23, y - 7, 57, 12, ink(0xfff6de), 0.37)
        }
        p.poly([V(0, 204), V(211, 134), V(501, 246), V(690, 175), V(886, 239),
                V(989, 193), V(1145, 240), V(1421, 142), V(1600, 206),
                V(1600, 314), V(0, 314)], ink(0x91b6b7))
        for summit in [V(230, 154), V(448, 97), V(614, 165), V(1280, 140), V(1507, 96)] {
            let x = summit.x, y = summit.y
            p.poly([V(x - 254, 313), V(x - 75, y + 57), summit, V(x + 217, 313)], ink(0x769eaa))
            p.poly([summit, V(x + 217, 313), V(x + 9, y + 87)], ink(0xb8cfc5))
            p.poly([V(x - 75, y + 57), summit, V(x + 58, y + (313 - y) * 58 / 217),
                    V(x + 23, y + 28), V(x + 14, y + 41), V(x - 6, y + 24),
                    V(x - 42, y + 49), V(x - 35, y + 36)], ink(0xf6f1da))
        }
        p.poly([V(0, 200), V(190, 243), V(409, 204), V(641, 265), V(812, 248),
                V(994, 284), V(1313, 217), V(1600, 243), V(1600, 340), V(0, 340)], ink(0x588a84))
        p.rect(0, 282, 1600, 86, ink(0x87bdb7))
        for i in 0..<21 {
            let x = Double(i * 197 % 997 + 300) + 10 * sin(f.t + Double(i))
            let y = Double(i * 31 % 52 + 286)
            p.line([V(x, y), V(x + Double(15 + i % 5 * 12), y)], 2, sun, 0.47)
        }
        p.poly([V(0, 233), V(208, 264), V(515, 339), V(827, 327), V(1129, 352),
                V(1397, 272), V(1600, 238), V(1600, 1000), V(0, 1000)], grass(0xaac382))
        p.poly([V(0, 317), V(423, 376), V(662, 437), V(260, 551), V(0, 489)], grass(0xd1c67f))
        p.poly([V(1600, 323), V(1112, 407), V(900, 511), V(1600, 571)], grass(0xcfc57a))
        p.oval(554, 606, 461, 126, grass(0x97b678))
        p.oval(1331, 678, 336, 131, grass(0x8eae72))
        p.poly([V(0, 740), V(570, 702), V(1026, 865), V(660, 1000), V(0, 1000)], grass(0xd3bc6d))
        for i in 0..<10 {
            let y = 756 + Double(i) * 16
            p.line([V(0, y), V(455, y - 28), V(735, y + 65)], 5, grass(0xf4d978), 0.54)
        }
        p.oval(1323, 992, 764, 164, grass(0x799e63))
        p.oval(30, 1022, 678, 154, grass(0x709766))
        let creek = [V(1083, 332), V(1028, 399), V(1015, 497), V(1040, 593),
                     V(1023, 704), V(1025, 776), V(1103, 857), V(1085, 924), V(961, 1038)]
        p.line(creek, 68, grass(0x6d935e))
        p.line(creek, 59, ink(0xe3cf9a))
        p.line(creek, 49, ink(0x508f8b))
        p.line(creek, 42, ink(0x83bfba))
        for i in 1..<creek.count - 1 {
            let at = creek[i] + V(sin(f.t * 1.2 + Double(i)) * 7, 0)
            p.line([at - V(9, 0), at + V(9, 0)], 3, ink(0xe2f8e2), 0.7)
        }
    }

    private func trees(_ p: Painter, _ f: Frame, _ s: ProgressState,
                       _ ink: (UInt32) -> UInt32, _ front: Bool) {
        let back = [V(48, 387), V(134, 355), V(207, 385), V(262, 361), V(336, 422),
                    V(556, 383), V(603, 368), V(1287, 421), V(1373, 384), V(1484, 408),
                    V(390, 639), V(462, 619), V(599, 611), V(1162, 618), V(1233, 641)]
        let near = [V(21, 700), V(115, 783), V(211, 863), V(332, 918), V(487, 966),
                    V(630, 1012), V(1287, 984), V(1383, 888), V(1484, 792), V(1577, 732)]
        for (i, base) in (front ? near : back).enumerated() {
            let h = Double(60 + (i * 41) % 46) * (front ? 1.95 : 0.87)
            let w = h * 0.32
            let x = base.x, y = base.y
            let tip = V(x + sin(f.t + x) * 1.5, y - h)
            let green = ink(i % 2 == 0 ? 0x38695b : 0x46785d)
            let light = ink(f.weather == .snow ? 0xe9f1ec : 0x74a070)
            p.oval(x + w * 0.4, y, w * 1.3, w * 0.32, ink(0x304934), 0.27)
            p.rect(x - h * 0.034, y - h * 0.3, h * 0.068, h * 0.32, ink(0x654637))
            p.poly([V(x - w, y - h * 0.1), tip, V(x + w, y - h * 0.1)], green)
            p.poly([tip, V(x + w * 0.82, y - h * 0.32), V(x, y - h * 0.39)], light)
            p.poly([tip, V(x - w * 0.67, y - h * 0.48), V(x + w * 0.58, y - h * 0.48)], green)
        }
        guard !front else { return }
        let grove = [V(621, 499), V(660, 479), V(1106, 603), V(614, 749),
                     V(930, 484), V(926, 741), V(1091, 442), V(678, 752)]
        for at in grove.prefix(max(0, s.focus)) {
            let x = at.x, y = at.y
            p.oval(x + 7, y, 27, 7, ink(0x466443), 0.31)
            p.line([at, at - V(0, 41)], 7, ink(0x6e4935))
            p.oval(x, y - 45, 32, 29, ink(0xca756b))
            p.oval(x + 9, y - 52, 26, 25, ink(0xffb69d))
            p.oval(x - 13, y - 59, 20, 17, ink(0xf59886))
            p.oval(x, y - 65, 14, 12, ink(0xffd5b3))
        }
    }

    private func station(_ p: Painter, _ f: Frame, _ at: V, _ id: Int, _ visited: Bool,
                         _ ink: (UInt32) -> UInt32) {
        let x = at.x, y = at.y - 25
        let roof = ink(Self.roofs[id])
        let lit = mix(0x634e42, 0xffd488, f.night)
        p.oval(x + 6, y, 92, 13, ink(0x4d5236), 0.25)
        p.rect(x - 80, y - 6, 160, 16, ink(0x89705d))
        p.rect(x - 80, y - 9, 160, 15, ink(0xe4c99c))
        p.rect(x - 80, y + 4, 160, 2, ink(0xffebba))
        p.rect(x - 43, y - 38, 86, 38, ink(0xffe5b2))
        p.rect(x + 29, y - 38, 14, 38, ink(0xc6936a))
        p.rect(x - 14, y - 23, 16, 23, ink(0x775040))
        for dx in [-33.0, 10.0] {
            p.rect(x + dx, y - 21, 12, 14, lit)
            p.rect(x + dx + 5, y - 21, 2, 14, ink(0xffe8c2))
            p.oval(x + dx + 6, y - 15, 16, 16, 0xffbc69, f.night * 0.16)
        }
        p.rect(x - 47, y - 32, 92, 6, ink(0x7a4937))
        p.rect(x + 18, y - 59, 9, 20, ink(0xa16c50))
        p.poly([V(x - 51, y - 29), V(x - 33, y - 53), V(x + 31, y - 53), V(x + 51, y - 29)], roof)
        p.line([V(x - 32, y - 53), V(x + 31, y - 53)], 3, ink(0xffc684))
        p.poly([V(x - 25, y - 28), V(x - 6, y - 45), V(x + 13, y - 28)], ink(0xffe9be))
        p.line([V(x - 24, y - 28), V(x - 6, y - 45), V(x + 12, y - 28)], 4, ink(0x604638))
        p.oval(x - 6, y - 33, 4, 4, lit)
        p.line([V(x + 59, y), V(x + 59, y - 61)], 3, ink(0x5b5547))
        p.oval(x + 59, y - 62, 3.5, 3.5, 0xffd678)
        if visited {
            let wave = sin(f.t * 3 + x) * 3
            p.poly([V(x + 60, y - 60), V(x + 89, y - 54 + wave), V(x + 60, y - 43)], 0xe9603e)
            p.line([V(x + 62, y - 58), V(x + 82, y - 54 + wave)], 2, 0xffdc87)
        }
    }

    private func train(_ p: Painter, _ f: Frame, _ side: Int, _ ink: (UInt32) -> UInt32) {
        let red = (side == 0) != reversed
        let paint = ink(red ? 0xca5037 : 0x237578)
        let metal = ink(0x293c41)
        let brass = ink(0xffc369)
        let window = mix(ink(0x3b6160), 0xffdc8c, f.night)
        func route(_ d: Double) -> V { Self.track(side, d, committed[side]) }
        // Measure the chord on the bends so the couplers stay together.
        var centres = [phase]
        var current = phase
        for _ in 0..<2 {
            var gap = 51.0
            let lead = route(current)
            for _ in 0..<3 {
                gap *= 51 / lead.distance(to: route(current - gap))
            }
            current -= gap
            centres.append(current)
        }
        let cars = centres.map(route)
        p.line(cars.map { $0 + V(3, 5) }, 28, ink(0x45362f), 0.35)
        p.line(cars, 7, metal)
        let order = cars.indices.sorted { cars[$0].y < cars[$1].y }
        var chimney = cars[0]
        for i in order {
            let c = cars[i]
            let dist = centres[i]
            let tangent = route(dist + 7) - route(dist - 7)
            let along = tangent * (1 / tangent.length)
            let across = V(-along.y, along.x)
            func local(_ x: Double, _ y: Double, _ up: Double) -> V {
                c + along * x + across * y - V(0, up)
            }
            func stripe(_ start: Double, _ end: Double, _ height: Double, _ width: Double, _ color: UInt32) {
                p.line([local(start, 0, height), local(end, 0, height)], width, color)
            }
            stripe(-15, 15, 3, 18, metal)
            for dx in [-13.0, 13.0] {
                let wheel = local(dx, along.x > 0 ? 10 : -10, 2)
                p.oval(wheel.x, wheel.y, 5, 5, metal)
                p.oval(wheel.x, wheel.y, 2.5, 2.5, brass)
            }
            stripe(-15, 15, 9, 18, paint)
            if i > 0 {
                stripe(-13, 13, 16, 21, ink(0xffde9f))
                for dx in [-14.0, -5.0, 5.0, 14.0] {
                    stripe(dx, dx + 0.5, 12, 6.5, window)
                }
                stripe(-13, 13, 26, 22, paint)
                stripe(-13, 13, 29, 14, ink(red ? 0xe97c52 : 0x4a9894))
                stripe(-13, 13, 33, 2, brass)
            } else {
                let lamp = local(24, 0, 13)
                p.oval(lamp.x, lamp.y, 21, 21, 0xffca61, 0.15 + f.night * 0.35)
                stripe(-13, 14, 15, 19, metal)
                stripe(12, 12.5, 16, 17, brass)
                stripe(6, 11, 17, 16, metal)
                stripe(-13, -9, 20, 20, paint)
                stripe(-13, -9, 21, 10, window)
                stripe(-14, -9, 32, 21, metal)
                stripe(-14, -9, 35, 16, ink(0x456165))
                p.oval(lamp.x, lamp.y, 4, 4, 0xfff2bd)
                chimney = local(11, 0, 34)
                p.line([local(11, 0, 20), chimney], 9, metal)
                p.oval(chimney.x, chimney.y, 7, 5, brass)
                p.oval(chimney.x, chimney.y, 5, 3, metal)
            }
        }
        let trail = 0.1 + 0.72 * min(1, abs(phase - Self.stop) / 68)
        for i in 0..<6 {
            let age = (f.t * 0.64 + Double(i) / 6).truncatingRemainder(dividingBy: 1)
            let drift = route(phase - age * 85) - cars[0]
            let plume = chimney + drift * trail
            let x = plume.x + 24 * age + sin(age * 9 + f.t) * 4
            p.oval(x, plume.y - age * 79, 5 + age * 17, 6 + age * 13, ink(0xfff9e8), (1 - age) * 0.82)
        }
    }
}
