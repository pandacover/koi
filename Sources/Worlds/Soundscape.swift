import Foundation

private let rate = Soundscape.sampleRate
private typealias Stereo = SIMD2<Double>
private let turn = 2 * Double.pi

// A shared low band anchors the sound. Independent, higher bands spread out
// towards the ears. Subtracting the slowest pole rejects DC and subsonics.
private struct Air {
    var floor = 0.0, low = 0.0, mid = 0.0, high = 0.0

    mutating func filter(_ noise: Double, bass: Double, body: Double, silk: Double) -> Double {
        floor += 0.008 * (noise - floor)
        low += 0.042 * (noise - low)
        mid += 0.19 * (noise - mid)
        high += 0.54 * (noise - high)
        return (low - floor) * bass + (mid - low) * body + (high - mid) * silk
    }
}

// A single short sound with a pitch contour, soft onset and a small difference
// in arrival time between the ears. The envelope ends at zero on both sides.
private struct Accent {
    var age = 0.0, duration = 0.0, wait = 0.0
    var hz = 0.0, glide = 0.0, gain = 0.0, pan = 0.0, grain = 0.0

    mutating func play(_ frequency: Double, _ sweep: Double, _ length: Double,
                       _ level: Double, _ position: Double, noise: Double = 0) {
        age = 0
        duration = length
        hz = frequency
        glide = sweep
        gain = level
        pan = position
        grain = noise
    }

    mutating func sample(_ noise: Double) -> Stereo {
        wait -= 1 / rate
        guard age < duration else { return .zero }
        let u = age / duration
        let envelope = min(1, u * 16) * (1 - u) * (1 - u)
        let phase = turn * age * (hz + 0.5 * glide * u)
        let lag = 0.00048 * turn * hz * pan
        age += 1 / rate
        let left = (sin(phase - lag) + noise * grain) * (1 - pan)
        let right = (sin(phase) + noise * grain) * (1 + pan)
        return Stereo(left, right) * (gain * envelope)
    }
}

public final class Soundscape {
    public static let sampleRate = 24_000.0
    public let world: WorldID
    public let weather: Weather
    private var seed = UInt64.random(in: 1...UInt64.max)
    private var time = 0.0
    private var center = Air(), left = Air(), right = Air()
    private var detail = Accent(), drop = Accent()
    private var secondBeat = false

    public init(world: WorldID, weather: Weather) {
        self.world = world
        self.weather = weather
        detail.wait = 0.4 + random() * 1.2
    }

    private func random() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 7
        seed ^= seed << 17
        return Double(seed >> 32) / 4_294_967_296
    }

    private func nextDetail() {
        let r = random(), pan = random() * 1.4 - 0.7
        detail.wait = 5 + random() * 11
        switch world {
        case .island, .garden, .clouds:
            // Distant, paired bird calls. The garden is closer to the canopy.
            let base = world == .garden ? 2100.0 : 1450.0
            let level = world == .clouds ? 0.003 : 0.006
            if secondBeat {
                detail.play(detail.hz + 220, -510, 0.19, level, detail.pan)
            } else {
                detail.play(base + r * 490, 370, 0.14, level, pan)
                detail.wait = 0.17 + random() * 0.12
            }
            secondBeat.toggle()
        case .pond, .ocean:
            let pitch = (world == .pond ? 510.0 : 170.0) * (1 + r)
            detail.play(pitch, pitch * 1.7, 0.13, 0.019, pan)
            detail.wait = 0.21 + random() * 3.6
        case .railway:
            detail.play(124 + r * 28, -52, 0.096, 0.026, 0.55 * sin(time * 0.31), noise: 0.42)
            detail.wait = secondBeat ? 0.51 : 0.15
            secondBeat.toggle()
        case .village:
            detail.play(270 + r * 350, -130, 0.024, 0.009, pan, noise: 1.3)
            detail.wait = 0.08 + random() * 1.5
        case .sand, .universe:
            let ratios = [1.0, 1.125, 1.5, 1.6875, 2.0]
            let pitch = (world == .sand ? 392.0 : 146.83) * ratios[Int(r * 5)]
            detail.play(pitch, 0, world == .sand ? 3.2 : 7, 0.012, pan)
            detail.wait += 3
        case .planes, .window:
            // A low passing boat on the bay or canal.
            detail.play(98 + 12 * r, -4, 5, 0.011, pan)
            detail.wait += 12
        }
    }

    public func sample() -> SIMD2<Double> {
        let t = time
        time += 1 / rate
        let gust = 0.64 + 0.24 * sin(0.57 * t) + 0.12 * sin(1.13 * t)
        let drift = 0.23 * sin(0.31 * t) + 0.14 * sin(0.79 * t)
        var bass: Double, body: Double, silk: Double
        var tone = Stereo.zero
        var rain = weather == .rain ? 1.0 : 0.0
        switch world {
        case .island:   (bass, body, silk) = (0.24, 0.10, 0.035)
        case .pond:     (bass, body, silk) = (0.13, 0.115, 0.05)
        case .window:
            (bass, body, silk) = (0.18, 0.05, 0.012)
            rain = max(rain, 0.52)
        case .railway:  (bass, body, silk) = (0.38, 0.09, 0.022)
        case .garden:   (bass, body, silk) = (0.12, 0.09, 0.064)
        case .planes:
            (bass, body, silk) = (0.25, 0.13, 0.04)
            body *= 0.74 + 0.26 * sin(0.85 * t + drift)
        case .village:  (bass, body, silk) = (0.23, 0.055, 0.018)
        case .ocean:
            (bass, body, silk) = (0.39, 0.037, 0.004)
            tone = Stereo(repeating: 0.009 * sin(turn * 81 * t + 9 * sin(0.46 * t)))
            rain *= 0.24
        case .clouds:   (bass, body, silk) = (0.21, 0.12, 0.025)
        case .sand:     (bass, body, silk) = (0.105, 0.074, 0.054)
        case .universe:
            (bass, body, silk) = (0.105, 0.017, 0.003)
            let root = turn * 73.415 * t
            tone = Stereo(sin(root * 1.5), sin(root * 1.5 + 0.65)) * 0.009
            tone += Stereo(repeating: sin(root) * 0.015)
        }

        var presence = 1.0
        switch weather {
        case .clear: break
        case .rain: presence = 0.68
        case .snow:
            body *= 0.49
            silk *= 0.21
            presence = 0.48
        case .mist:
            bass *= 1.15
            body *= 0.66
            silk *= 0.42
            presence = 0.65
        }
        let noise = random() * 2 - 1
        let mono = center.filter(noise, bass: bass, body: body * 0.42, silk: 0)
        let breeze = 0.46 + 0.54 * gust
        let middle = breeze * body + 0.12 * rain
        let treble = gust * silk + 0.085 * rain
        let l = left.filter(random() * 2 - 1, bass: bass * 0.36, body: middle, silk: treble)
        let r = right.filter(random() * 2 - 1, bass: bass * 0.36, body: middle, silk: treble)
        var result = Stereo(l * (1 - drift), r * (1 + drift))
        result += (tone + Stereo(repeating: mono)) * breeze
        if detail.wait <= 0 { nextDetail() }
        result += detail.sample(noise) * presence
        if rain > 0 {
            if drop.wait <= 0 {
                drop.play(710 + 1350 * random(), -280, 0.042, 0.016, random() * 1.6 - 0.8, noise: 0.5)
                drop.wait = 0.05 + random() * 0.21
            }
            result += drop.sample(noise) * (rain * presence)
        }
        return result
    }
}
