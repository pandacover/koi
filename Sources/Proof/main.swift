import Foundation
import Worlds

private final class SVGPainter: Painter {
    private var body = ""
    private var gradientCount = 0

    var document: String {
        """
        <svg xmlns="http://www.w3.org/2000/svg" width="1600" height="1000" viewBox="0 0 1600 1000"
             stroke-linecap="round" stroke-linejoin="round">
        \(body)</svg>

        """
    }

    private func hex(_ color: UInt32) -> String {
        String(format: "#%06X", color & 0xFFFFFF)
    }

    private func points(_ vertices: [V]) -> String {
        vertices.map { "\($0.x),\($0.y)" }.joined(separator: " ")
    }

    private func append(_ shape: String, _ opacity: Double) {
        guard opacity > 0 else { return }
        let alpha = opacity < 1 ? " opacity=\"\(opacity)\"" : ""
        body += "<\(shape)\(alpha)/>\n"
    }

    func gradient(_ top: UInt32, _ bottom: UInt32) {
        gradientCount += 1
        let id = "sky\(gradientCount)"
        body += """
        <defs>
          <linearGradient id="\(id)" x1="0%" y1="0%" x2="0%" y2="100%">
            <stop offset="0%" stop-color="\(hex(top))"/>
            <stop offset="100%" stop-color="\(hex(bottom))"/>
          </linearGradient>
        </defs>
        <rect width="1600" height="1000" fill="url(#\(id))"/>

        """
    }

    func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ color: UInt32, _ opacity: Double) {
        guard rx > 0, ry > 0 else { return }
        append(#"ellipse cx="\#(cx)" cy="\#(cy)" rx="\#(rx)" ry="\#(ry)" fill="\#(hex(color))""#, opacity)
    }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ opacity: Double) {
        guard w != 0, h != 0 else { return }
        let left = x + min(0, w)
        let top = y + min(0, h)
        append(#"rect x="\#(left)" y="\#(top)" width="\#(abs(w))" height="\#(abs(h))" fill="\#(hex(color))""#, opacity)
    }

    func poly(_ vertices: [V], _ color: UInt32, _ opacity: Double) {
        guard vertices.count >= 3 else { return }
        append(#"polygon points="\#(points(vertices))" fill="\#(hex(color))""#, opacity)
    }

    func line(_ vertices: [V], _ width: Double, _ color: UInt32, _ opacity: Double) {
        guard vertices.count >= 2, width > 0 else { return }
        append(#"polyline points="\#(points(vertices))" fill="none" stroke="\#(hex(color))" stroke-width="\#(width)""#, opacity)
    }
}

private func snapshot(_ id: WorldID, night: Double) -> String {
    var scene = id.scene()
    var state = ProgressState()
    let painter = SVGPainter()
    let ticks = 120
    let duration = 2.0
    let dt = duration / Double(ticks)
    // Anchor both clocks at the final frame so repeated exports are comparable.
    for tick in 1...ticks {
        let t = Double(tick) * dt
        let frame = Frame(t: t, now: 1_800_000_000 - duration + t, night: night, playing: false, weather: .clear)
        scene.step(dt, frame, &state)
        if tick == ticks {
            scene.draw(painter, frame, state)
        }
    }
    return painter.document
}

private func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2, !CommandLine.arguments[1].isEmpty else {
    fail("Usage: swift run Proof <directory>")
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
do {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for id in WorldID.allCases {
        for (suffix, night) in [("", 0.0), ("-night", 1.0)] {
            let file = directory.appendingPathComponent("\(id.rawValue)\(suffix).svg")
            try snapshot(id, night: night).write(to: file, atomically: true, encoding: .utf8)
            print(file.path)
        }
    }
} catch {
    fail("Proof: \(error)")
}
