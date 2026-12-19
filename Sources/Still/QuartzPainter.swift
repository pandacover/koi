import AppKit
import Worlds

private extension UInt32 {
    var redComponent: CGFloat { CGFloat((self >> 16) & 0xff) / 255 }
    var greenComponent: CGFloat { CGFloat((self >> 8) & 0xff) / 255 }
    var blueComponent: CGFloat { CGFloat(self & 0xff) / 255 }
}

final class QuartzPainter: Painter {
    private let context: CGContext
    private var lastFill: (UInt32, Double)?
    private var lastStroke: (UInt32, Double)?
    private var lastWidth: Double = 0
    private var vertices: [CGPoint] = []

    init(_ context: CGContext) {
        self.context = context
        context.setLineCap(.round)
        context.setLineJoin(.round)
    }

    func gradient(_ top: UInt32, _ bottom: UInt32) {
        let components: [CGFloat] = [
            top.redComponent, top.greenComponent, top.blueComponent, 1,
            bottom.redComponent, bottom.greenComponent, bottom.blueComponent, 1
        ]
        guard let ramp = CGGradient(colorSpace: CGColorSpaceCreateDeviceRGB(),
                                    colorComponents: components, locations: nil, count: 2) else { return }
        context.drawLinearGradient(ramp, start: .zero, end: CGPoint(x: 0, y: 1000),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private func setFill(_ color: UInt32, _ opacity: Double) {
        if let lastFill, lastFill == (color, opacity) { return }
        context.setFillColor(red: color.redComponent, green: color.greenComponent,
                             blue: color.blueComponent, alpha: min(1, opacity))
        lastFill = (color, opacity)
    }

    func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double,
              _ color: UInt32, _ opacity: Double) {
        guard opacity > 0, rx > 0, ry > 0 else { return }
        setFill(color, opacity)
        context.fillEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry))
    }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double,
              _ color: UInt32, _ opacity: Double) {
        guard opacity > 0, w != 0, h != 0 else { return }
        setFill(color, opacity)
        context.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    private func beginPath(_ points: [V]) {
        context.beginPath()
        if points.count == 2 {
            context.move(to: CGPoint(x: points[0].x, y: points[0].y))
            context.addLine(to: CGPoint(x: points[1].x, y: points[1].y))
            return
        }
        // Reuse storage and send the whole polyline to Quartz in one call.
        vertices.removeAll(keepingCapacity: true)
        vertices.reserveCapacity(points.count)
        for point in points {
            vertices.append(CGPoint(x: point.x, y: point.y))
        }
        context.addLines(between: vertices)
    }

    func poly(_ points: [V], _ color: UInt32, _ opacity: Double) {
        guard opacity > 0, points.count >= 3 else { return }
        setFill(color, opacity)
        beginPath(points)
        context.closePath()
        context.fillPath()
    }

    func line(_ points: [V], _ width: Double, _ color: UInt32, _ opacity: Double) {
        guard opacity > 0, width > 0, points.count >= 2 else { return }
        if lastStroke?.0 != color || lastStroke?.1 != opacity {
            context.setStrokeColor(red: color.redComponent, green: color.greenComponent,
                                   blue: color.blueComponent, alpha: min(1, opacity))
            lastStroke = (color, opacity)
        }
        if lastWidth != width {
            context.setLineWidth(width)
            lastWidth = width
        }
        beginPath(points)
        context.strokePath()
    }
}

@MainActor
func thumbnail(_ id: WorldID, progress: ProgressState, night: Double) -> NSImage {
    let size = NSSize(width: 480, height: 300)
    guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        return NSImage(size: size)
    }
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: size.width / 1600, y: -size.height / 1000)
    let f = Frame(t: 2, now: Date().timeIntervalSince1970, night: night, playing: false, weather: .clear)
    var scene = id.scene()
    var state = progress
    scene.step(0, f, &state)
    scene.draw(QuartzPainter(context), f, state)
    guard let image = context.makeImage() else { return NSImage(size: size) }
    return NSImage(cgImage: image, size: size)
}
