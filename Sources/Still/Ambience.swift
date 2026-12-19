#if os(macOS)
import AVFoundation
import Foundation
import Worlds

@MainActor
final class Ambience {
    private let output = Output()
    private var last: Setting?

    init() {}

    func update(world: WorldID, weather: Weather, volume: Double) {
        guard volume.isFinite, volume > 0 else { stop(); return }
        let setting = Setting(world: world, weather: weather, volume: Float(min(volume, 1)))
        guard last != setting else { return }
        last = setting
        output.apply(setting)
    }

    func stop() {
        guard last != nil else { return }
        last = nil
        output.apply(nil)
    }

    deinit { output.apply(nil) }
}

private struct Setting: Equatable {
    let world: WorldID
    let weather: Weather
    let volume: Float
}

private let rate = Soundscape.sampleRate

// All mutable state, including the AVAudioEngine graph, lives on this queue.
// The player only hands back buffer indices. No synthesis runs in its callback.
private final class Output: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Still.ambience", qos: .utility)
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var observer: NSObjectProtocol?
    private var buffers: [AVAudioPCMBuffer] = []
    private var generation = 0
    private var target: Setting?
    private var current: Soundscape?
    private var previous: Soundscape?
    private var fade = 0.0

    func apply(_ setting: Setting?) {
        queue.async { [self] in
            target = setting
            guard let setting else {
                player?.volume = 0
                // Let the mixer settle. A fast unmute can reuse the live graph.
                queue.asyncAfter(deadline: .now() + .milliseconds(40)) { [self] in
                    if target == nil { close() }
                }
                return
            }
            if engine?.isRunning != true { start(setting) }
            player?.volume = setting.volume
        }
    }

    private func start(_ setting: Setting) {
        close()
        let graph = AVAudioEngine()
        let node = AVAudioPlayerNode()
        let hardware = graph.outputNode.outputFormat(forBus: 0)
        guard hardware.channelCount > 0, hardware.sampleRate > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }
        let pool = (0..<3).compactMap { _ in AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2400) }
        guard pool.count == 3 else { return }
        graph.attach(node)
        graph.connect(node, to: graph.mainMixerNode, format: format)
        node.volume = setting.volume
        do { try graph.start() } catch { return }

        engine = graph
        player = node
        buffers = pool
        let session = generation
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: graph, queue: nil
        ) { [weak self, queue] _ in
            queue.async { [weak self] in
                guard let self, self.generation == session, let setting = self.target else { return }
                self.start(setting)
            }
        }
        for index in pool.indices { enqueue(index) }
        if graph.isRunning { node.play() }
    }

    private func close() {
        generation &+= 1
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        buffers.removeAll()
        current = nil
        previous = nil
        fade = 0
    }

    private func enqueue(_ index: Int) {
        guard let player else { return }
        let buffer = buffers[index]
        buffer.frameLength = buffer.frameCapacity
        guard let channels = buffer.floatChannelData else { return }
        // Finish the active crossfade before taking the latest request. Even
        // rapid scrolling through worlds needs at most two synthesizers.
        if let target, current == nil || (fade >= 1 && (current?.world != target.world || current?.weather != target.weather)) {
            previous = current
            current = Soundscape(world: target.world, weather: target.weather)
            fade = 0
        }
        guard let current else { return }
        let step = 1 / (rate * (previous == nil ? 0.25 : 1.2))
        for i in 0..<Int(buffer.frameLength) {
            var pair = current.sample()
            if fade < 1 {
                let outgoing = previous?.sample() ?? .zero
                let weight = fade * fade * (3 - 2 * fade)
                pair = outgoing + (pair - outgoing) * weight
                fade = min(1, fade + step)
            }
            channels[0][i] = Float(pair.x)
            channels[1][i] = Float(pair.y)
        }
        if fade >= 1 { previous = nil }
        let session = generation
        player.scheduleBuffer(buffer, completionCallbackType: .dataConsumed) { [weak self, queue] _ in
            queue.async { [weak self] in
                guard let self, self.generation == session else { return }
                self.enqueue(index)
            }
        }
    }
}
#endif
