// swift Scripts/Icon.swift <output.iconset>
import AppKit

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGRect(x: 0, y: 0, width: 1024, height: 1024)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    let r = CGFloat((hex >> 16) & 255) / 255
    let g = CGFloat((hex >> 8) & 255) / 255
    let b = CGFloat(hex & 255) / 255
    return CGColor(colorSpace: rgb, components: [r, g, b, alpha])!
}

func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

// Closed silhouettes in a top-left, 1024-point design space. Each segment
// is either a line endpoint or two cubic control points and an endpoint.
func shape(_ x: CGFloat, _ y: CGFloat, _ segments: [CGFloat]...) -> CGPath {
    let path = CGMutablePath()
    path.move(to: point(x, y))
    for s in segments {
        if s.count == 2 {
            path.addLine(to: point(s[0], s[1]))
        } else {
            precondition(s.count == 6)
            path.addCurve(to: point(s[4], s[5]), control1: point(s[0], s[1]),
                          control2: point(s[2], s[3]))
        }
    }
    path.closeSubpath()
    return path
}

struct Illustration {
    let ctx: CGContext
    let pixels: Int

    func fill(_ ink: UInt32, _ path: CGPath, _ opacity: CGFloat = 1) {
        ctx.setFillColor(color(ink, opacity))
        ctx.addPath(path)
        ctx.fillPath()
    }

    func wash(_ top: UInt32, _ bottom: UInt32, _ y1: CGFloat, _ y2: CGFloat, _ path: CGPath) {
        let ramp = CGGradient(colorsSpace: rgb, colors: [color(top), color(bottom)] as CFArray,
                              locations: nil)!
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(ramp, start: point(0, y1), end: point(0, y2),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    func glow(_ ink: UInt32, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ opacity: CGFloat) {
        let ramp = CGGradient(colorsSpace: rgb, colors: [color(ink, opacity), color(ink, 0)] as CFArray,
                              locations: nil)!
        ctx.drawRadialGradient(ramp, startCenter: point(x, y), startRadius: 0,
                               endCenter: point(x, y), endRadius: radius, options: [])
    }

    func oval(_ ink: UInt32, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ opacity: CGFloat = 1) {
        ctx.setFillColor(color(ink, opacity))
        ctx.fillEllipse(in: CGRect(x: x - w, y: y - h, width: 2 * w, height: 2 * h))
    }

    func draw() {
        let tile = shape(512, 100, [661, 100], [751, 100, 796, 100, 844, 130],
                         [865, 143, 881, 159, 894, 180], [924, 228, 924, 273, 924, 363],
                         [924, 661], [924, 751, 924, 796, 894, 844], [881, 865, 865, 881, 844, 894],
                         [796, 924, 751, 924, 661, 924], [363, 924], [273, 924, 228, 924, 180, 894],
                         [159, 881, 143, 865, 130, 844], [100, 796, 100, 751, 100, 661],
                         [100, 363], [100, 273, 100, 228, 130, 180], [143, 159, 159, 143, 180, 130],
                         [228, 100, 273, 100, 363, 100])
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -CGFloat(pixels) / 72),
                      blur: CGFloat(pixels) / 42, color: color(0x031620, 0.32))
        fill(0x0A293A, tile)
        ctx.restoreGState()
        ctx.addPath(tile)
        ctx.clip()
        wash(0x081E35, 0x126166, 100, 606, tile)
        glow(0x64DACC, 541, 556, 478, 0.78)
        glow(0xFFE1A1, 732, 315, 289, 0.24)
        sky()
        island()
        tree()
        if pixels >= 64 { details() }

        ctx.addPath(tile)
        ctx.setLineWidth(7)
        ctx.setStrokeColor(color(0xDAFFF8, 0.23))
        ctx.strokePath()
    }

    func sky() {
        glow(0xFFE1A1, 722, 297, 140, 0.36)
        wash(0xFFFBE0, 0xFFD28C, 206, 382, shape(743, 203,
            [710, 242, 734, 325, 826, 305], [816, 365, 757, 403, 698, 379],
            [606, 342, 637, 198, 743, 203]))
        if pixels >= 32 {
            for (x, y, r): (CGFloat, CGFloat, CGFloat) in [(245, 290, 21), (600, 199, 13), (790, 243, 12)] {
                ctx.saveGState()
                ctx.translateBy(x: x, y: y)
                ctx.scaleBy(x: r, y: r)
                fill(0xFFF2CA, shape(0, -1.3, [0.15, -0.32, 0.22, -0.18, 1, 0],
                    [0.22, 0.18, 0.15, 0.32, 0, 1.3], [-0.15, 0.32, -0.22, 0.18, -1, 0],
                    [-0.22, -0.18, -0.15, -0.32, 0, -1.3]))
                ctx.restoreGState()
            }
        }
        if pixels >= 128 {
            for (x, y): (CGFloat, CGFloat) in [(190, 359), (310, 211), (407, 173), (549, 171),
                (641, 246), (718, 163), (859, 360), (196, 670), (734, 750), (367, 785)] {
                oval(0xFFEFBD, x, y, 3, 3, 0.84)
            }
        }
        fill(0xD8F9E3, shape(126, 486, [146, 478, 151, 451, 195, 452],
            [205, 395, 274, 394, 295, 441], [332, 432, 346, 462, 355, 471],
            [378, 470, 389, 482, 403, 486], [302, 496, 206, 497, 126, 486]), 0.83)
        fill(0xB6E6D8, shape(615, 503, [634, 499, 645, 477, 679, 480],
            [689, 453, 713, 447, 737, 454], [759, 404, 835, 410, 845, 468],
            [872, 467, 884, 487, 910, 493], [844, 505, 736, 505, 615, 503]), 0.66)
        fill(0xD9F7D8, shape(717, 472, [734, 461, 741, 465, 750, 454],
            [778, 403, 838, 431, 845, 468], [820, 455, 770, 481, 717, 472]), 0.42)
        wash(0x195D64, 0x092537, 633, 918, shape(99, 643,
            [239, 659, 285, 608, 416, 637], [531, 681, 723, 624, 925, 615], [925, 926], [99, 926]))
        glow(0x64DBBB, 514, 694, 336, 0.36)
    }

    func island() {
        wash(0x12404A, 0x0A2436, 594, 815, shape(212, 591, [788, 580], [763, 641],
            [722, 674], [700, 723], [634, 741], [609, 783], [561, 791], [527, 834],
            [458, 813], [422, 768], [371, 753], [330, 701], [287, 693], [269, 654], [234, 642]))
        fill(0x266460, shape(212, 591, [383, 616], [330, 701], [287, 693], [269, 654], [234, 642]))
        fill(0x143F44, shape(269, 654, [303, 609], [342, 622], [287, 693]))
        fill(0x235453, shape(330, 701, [383, 616], [438, 651], [422, 768], [371, 753]))
        fill(0x31756A, shape(330, 701, [383, 616], [401, 625], [371, 753]))
        fill(0x175151, shape(422, 768, [476, 710], [500, 775], [527, 834], [458, 813]))
        fill(0x24665F, shape(700, 723, [667, 632], [788, 580], [763, 641], [722, 674]))
        fill(0x0E3540, shape(700, 723, [690, 681], [763, 641], [722, 674]))
        fill(0x0D353D, shape(212, 590, [788, 580], [766, 628], [686, 665], [632, 650],
            [531, 692], [444, 667], [361, 668], [311, 635], [234, 642]))
        wash(0x80CE87, 0x21805F, 548, 653, shape(204, 591,
            [215, 527, 353, 529, 454, 528], [562, 507, 737, 517, 796, 577],
            [812, 608, 768, 621, 739, 621], [716, 647, 654, 635, 629, 644],
            [491, 682, 434, 635, 382, 648], [329, 659, 302, 620, 266, 622],
            [228, 625, 204, 608, 204, 591]))
        wash(0xFFE59A, 0x73CF87, 527, 633, shape(204, 586,
            [233, 542, 297, 521, 376, 530], [416, 520, 497, 532, 561, 517],
            [642, 500, 779, 532, 797, 580], [759, 617, 713, 594, 664, 618],
            [599, 640, 506, 640, 418, 621], [313, 633, 281, 598, 250, 605],
            [228, 603, 208, 598, 204, 586]))
        oval(0x297A55, 420, 573, 133, 21, 0.44)
        fill(0x53BCB0, shape(574, 545, [692, 546, 535, 589, 646, 607], [655, 622], [562, 635],
            [515, 592, 648, 566, 574, 545]))
        // A ribbon of water disappears into the mist below the rock.
        wash(0xC5FFF0, 0x259B9F, 620, 796, shape(562, 634,
            [587, 631, 630, 625, 646, 612], [676, 659, 621, 762, 641, 802],
            [622, 812, 587, 814, 554, 808], [570, 752, 546, 683, 562, 634]))
        fill(0xF0FFDF, shape(562, 634, [579, 629], [561, 676, 585, 716, 559, 770],
            [564, 723, 546, 682, 562, 634]))
        fill(0x0E7F90, shape(646, 612, [676, 659, 621, 762, 641, 802], [602, 806],
            [636, 735, 617, 656, 646, 612]), 0.5)
        fill(0x82D1C5, shape(447, 814, [470, 812, 482, 794, 520, 797],
            [532, 768, 571, 766, 590, 778], [614, 740, 670, 749, 680, 784],
            [717, 778, 725, 802, 769, 805], [673, 828, 527, 827, 447, 814]))
        fill(0xD6F6DE, shape(520, 797, [532, 768, 571, 766, 590, 778],
            [614, 740, 670, 749, 680, 784], [640, 766, 641, 803, 520, 797]))
    }

    func tree() {
        // The dark underside frames the fork of the trunk.
        wash(0xF38447, 0xA83A36, 306, 483, shape(272, 383,
            [270, 328, 318, 304, 357, 308], [389, 235, 492, 221, 545, 288],
            [616, 284, 666, 339, 634, 391], [646, 445, 568, 478, 522, 449],
            [493, 473, 461, 464, 434, 449], [399, 491, 309, 488, 307, 446],
            [286, 440, 264, 407, 272, 383]))
        wash(0x812E31, 0x352F38, 374, 548, shape(375, 578,
            [455, 565, 442, 513, 422, 475], [407, 448, 360, 451, 348, 397],
            [375, 432, 390, 421, 421, 437], [418, 405, 436, 376, 461, 355],
            [433, 420, 450, 439, 466, 462], [515, 424, 552, 432, 579, 383],
            [570, 438, 518, 443, 488, 487], [472, 516, 484, 559, 528, 573],
            [484, 570, 468, 566, 451, 580], [431, 570, 398, 583, 375, 578]))
        fill(0xC76039, shape(515, 573, [469, 560, 458, 504, 480, 479],
            [507, 447, 541, 435, 558, 425], [540, 442, 506, 453, 488, 487],
            [472, 516, 484, 559, 528, 573]))
        fill(0xFFAC53, shape(501, 557, [474, 535, 473, 501, 497, 475],
            [482, 508, 487, 537, 501, 557]))
        wash(0xFFC064, 0xEE6339, 319, 448, shape(264, 390,
            [251, 339, 294, 299, 350, 305], [372, 280, 423, 311, 425, 350],
            [460, 389, 413, 422, 362, 412], [337, 456, 275, 439, 264, 390]))
        wash(0xFFCC72, 0xF7763C, 305, 437, shape(466, 376,
            [479, 304, 537, 282, 588, 309], [651, 316, 672, 406, 609, 429],
            [583, 439, 561, 428, 555, 409], [510, 423, 468, 412, 466, 376]))
        fill(0xD95032, shape(342, 339, [345, 283, 520, 244, 578, 316],
            [576, 353, 528, 394, 484, 377], [467, 397, 408, 388, 401, 364],
            [378, 370, 350, 355, 342, 339]), 0.7)
        wash(0xFFE38A, 0xFF873B, 213, 352, shape(333, 315,
            [329, 274, 363, 245, 402, 246], [446, 178, 558, 209, 564, 278],
            [614, 328, 542, 370, 499, 350], [474, 380, 404, 368, 397, 338],
            [368, 355, 336, 341, 333, 315]))
        fill(0xFFF1B3, shape(397, 253, [428, 192, 525, 199, 556, 252],
            [532, 236, 512, 242, 496, 232], [463, 215, 432, 250, 397, 253]))
        fill(0xFFE59A, shape(269, 345, [286, 314, 315, 302, 332, 306],
            [332, 323], [305, 314, 288, 340, 269, 345]))
        fill(0xFFDD84, shape(585, 309, [618, 313, 645, 346, 643, 380],
            [630, 347, 609, 351, 607, 337], [602, 326, 596, 321, 585, 328]))
    }

    func details() {
        fill(0x318360, shape(246, 570, [254, 546, 274, 538, 299, 547],
            [313, 509, 361, 515, 366, 551], [384, 550, 396, 564, 396, 571]))
        fill(0x559F5A, shape(654, 567, [662, 552, 672, 542, 685, 548],
            [706, 521, 738, 543, 744, 560], [761, 559, 770, 570, 777, 578]))
        fill(0xFFE58B, shape(680, 549, [698, 520, 730, 536, 739, 549],
            [723, 545, 714, 544, 707, 551], [702, 545, 692, 546, 680, 549]))
        fill(0xFFB44D, shape(649, 427, [663, 424, 677, 413, 679, 400],
            [660, 400, 651, 411, 649, 427]))
        fill(0xFFDA7C, shape(553, 500, [552, 483, 563, 477, 585, 478],
            [580, 492, 567, 501, 553, 500]))
        if pixels < 128 { return }
        for (x, y): (CGFloat, CGFloat) in [(355, 306), (369, 293), (428, 271), (509, 260),
            (521, 269), (290, 369), (375, 378), (568, 367), (609, 385), (484, 320),
            (357, 550), (314, 537), (279, 558), (717, 558), (502, 595)] {
            oval(0xFFF09D, x, y, 6, 4, 0.89)
        }
        oval(0xFFFBD5, 592, 572, 22, 2, 0.77)
        oval(0xFFFBD5, 570, 601, 14, 2)
        oval(0xFFFBD5, 622, 618, 24, 3)
        oval(0xEFFFC6, 589, 693, 2, 38, 0.69)
        oval(0xC8FFF1, 607, 733, 2, 26, 0.58)
        oval(0xADDFCA, 270, 744, 51, 3, 0.35)
        oval(0xADDFCA, 325, 756, 36, 2, 0.26)
        oval(0xADDFCA, 737, 831, 55, 2, 0.26)
    }
}

enum IconError: Error { case bitmap(Int), encoding(Int) }

func render(_ pixels: Int) throws -> CGImage {
    // Supersample the small renditions to keep the crescent tips and branches smooth.
    let side = max(512, pixels)
    func bitmap(_ size: Int) throws -> CGContext {
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: rgb,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw IconError.bitmap(size) }
        return ctx
    }
    let ctx = try bitmap(side)
    ctx.translateBy(x: 0, y: CGFloat(side))
    let scale = CGFloat(side) / canvas.width
    ctx.scaleBy(x: scale, y: -scale)
    Illustration(ctx: ctx, pixels: pixels).draw()
    guard let image = ctx.makeImage() else { throw IconError.bitmap(side) }
    if pixels == side { return image }
    let target = try bitmap(pixels)
    target.interpolationQuality = .high
    target.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    guard let result = target.makeImage() else { throw IconError.bitmap(pixels) }
    return result
}

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: swift Scripts/Icon.swift <output.iconset>\n", stderr)
    exit(64)
}
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        let rep = NSBitmapImageRep(cgImage: try render(pixels))
        rep.size = NSSize(width: size, height: size)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw IconError.encoding(pixels)
        }
        try png.write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}
