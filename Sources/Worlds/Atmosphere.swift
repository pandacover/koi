import Foundation

public enum Atmosphere {
    /// Local twilight runs from 05:00 to 07:00 and 17:00 to 19:00.
    public static func night(at date: Date, calendar: Calendar = .current) -> Double {
        let clock = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let minutes = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        let seconds = Double(clock.second ?? 0) + Double(clock.nanosecond ?? 0) * 1e-9
        let fromNoon = abs(Double(minutes - 720) + seconds / 60)
        let u = min(1, max(0, (fromNoon - 300) / 120))
        return u * u * (3 - 2 * u)
    }

    private struct Particle {
        let x, y, depth, phase: Double
    }

    // Seed once so every frame can be sampled directly, even after a pause.
    private static let particles: [Particle] = {
        var seed: UInt32 = 0x51A7
        func sample() -> Double {
            seed = seed &* 1664525 &+ 1013904223
            return Double(seed) / 4294967296
        }
        return (0..<112).map { _ in
            Particle(x: sample(), y: sample(), depth: sample(), phase: sample() * 2 * .pi)
        }
    }()

    // Wrap only after the entire particle has left the canvas.
    private static func wrap(_ position: Double, span: Double, margin: Double) -> Double {
        let period = span + 2 * margin
        return position - floor((position + margin) / period) * period
    }

    public static func draw(_ p: Painter, _ f: Frame) {
        let t = f.t
        switch f.weather {
        case .clear:
            return
        case .rain:
            let color = mix(0xE3F4F6, 0xA5C6DF, f.night)
            for drop in particles {
                let speed = 315 + 305 * drop.depth
                let x = wrap(drop.x * 1600 - 0.18 * speed * t, span: 1600, margin: 6)
                let y = wrap(drop.y * 1000 + speed * t, span: 1000, margin: 24)
                let length = speed * 0.032
                let tail = V(x + 0.18 * length, y - length)
                p.line([tail, V(x, y)], 0.7 + 0.7 * drop.depth, color, 0.13 + 0.21 * drop.depth)
            }
        case .snow:
            let color = mix(0xFFFEF5, 0xD7E5F9, f.night)
            for flake in particles.prefix(80) {
                let speed = 17 + 34 * flake.depth
                let sway = 15 * sin(flake.phase + t * (0.38 + 0.26 * flake.depth))
                let x = wrap(flake.x * 1600 + 0.24 * speed * t + sway, span: 1600, margin: 5)
                let y = wrap(flake.y * 1000 + speed * t, span: 1000, margin: 5)
                let r = 0.9 + 2.1 * flake.depth
                p.oval(x, y, r, r, color, 0.24 + 0.44 * flake.depth)
            }
        case .mist:
            let color = mix(0xF1F4E9, 0xA1BAD1, f.night)
            for wisp in particles.prefix(16) {
                let speed = 4 + 9 * wisp.depth
                let x = wrap(wisp.x * 2400 - 400 + speed * t, span: 1600, margin: 400)
                let y = 300 + 580 * wisp.y + 14 * sin(wisp.phase + 0.13 * t)
                let width = 240 + 150 * wisp.depth
                let height = 35 + 48 * wisp.depth
                // Feather each bank with nested, nearly transparent washes.
                for layer in 0..<6 {
                    let scale = 1 - 0.13 * Double(layer)
                    p.oval(x, y, width * scale, height * scale, color, 0.016)
                }
            }
        }
    }
}
