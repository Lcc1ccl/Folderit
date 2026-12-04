// Draw the Folderit mark in a 128-unit artboard, then export a 1024px PNG master.
// Run from the repository root: swift scripts/artwork/draw-icon.swift scripts/artwork/Folderit.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("Usage: swift draw-icon.swift <output.png>\n".utf8))
    exit(2)
}

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let pixels = 1024
let canvas = CGContext(
    data: nil,
    width: pixels,
    height: pixels,
    bitsPerComponent: 8,
    bytesPerRow: pixels * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
canvas.scaleBy(x: 8, y: 8)
canvas.translateBy(x: 0, y: 128)
canvas.scaleBy(x: 1, y: -1)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255,
        green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255,
        alpha: alpha
    )
}

// Continuous-curvature squircle matching the native macOS icon grid.
func continuousRoundedRect(_ rect: CGRect, radius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let minX = rect.minX, maxX = rect.maxX
    let minY = rect.minY, maxY = rect.maxY
    let ext = min(r * 1.528665, min(rect.width, rect.height) / 2)
    let c1 = r * 1.088493, c2 = r * 0.868407, c3 = r * 0.631494
    let c4 = r * 0.372824, c5 = r * 0.169060, c6 = r * 0.074911

    path.move(to: CGPoint(x: minX + ext, y: minY))
    path.addLine(to: CGPoint(x: maxX - ext, y: minY))
    path.addCurve(
        to: CGPoint(x: maxX - c3, y: minY + c6),
        control1: CGPoint(x: maxX - c1, y: minY),
        control2: CGPoint(x: maxX - c2, y: minY)
    )
    path.addCurve(
        to: CGPoint(x: maxX - c6, y: minY + c3),
        control1: CGPoint(x: maxX - c4, y: minY + c5),
        control2: CGPoint(x: maxX - c5, y: minY + c4)
    )
    path.addCurve(
        to: CGPoint(x: maxX, y: minY + ext),
        control1: CGPoint(x: maxX, y: minY + c2),
        control2: CGPoint(x: maxX, y: minY + c1)
    )

    path.addLine(to: CGPoint(x: maxX, y: maxY - ext))
    path.addCurve(
        to: CGPoint(x: maxX - c6, y: maxY - c3),
        control1: CGPoint(x: maxX, y: maxY - c1),
        control2: CGPoint(x: maxX, y: maxY - c2)
    )
    path.addCurve(
        to: CGPoint(x: maxX - c3, y: maxY - c6),
        control1: CGPoint(x: maxX - c5, y: maxY - c4),
        control2: CGPoint(x: maxX - c4, y: maxY - c5)
    )
    path.addCurve(
        to: CGPoint(x: maxX - ext, y: maxY),
        control1: CGPoint(x: maxX - c2, y: maxY),
        control2: CGPoint(x: maxX - c1, y: maxY)
    )

    path.addLine(to: CGPoint(x: minX + ext, y: maxY))
    path.addCurve(
        to: CGPoint(x: minX + c3, y: maxY - c6),
        control1: CGPoint(x: minX + c1, y: maxY),
        control2: CGPoint(x: minX + c2, y: maxY)
    )
    path.addCurve(
        to: CGPoint(x: minX + c6, y: maxY - c3),
        control1: CGPoint(x: minX + c4, y: maxY - c5),
        control2: CGPoint(x: minX + c5, y: maxY - c4)
    )
    path.addCurve(
        to: CGPoint(x: minX, y: maxY - ext),
        control1: CGPoint(x: minX, y: maxY - c2),
        control2: CGPoint(x: minX, y: maxY - c1)
    )

    path.addLine(to: CGPoint(x: minX, y: minY + ext))
    path.addCurve(
        to: CGPoint(x: minX + c6, y: minY + c3),
        control1: CGPoint(x: minX, y: minY + c1),
        control2: CGPoint(x: minX, y: minY + c2)
    )
    path.addCurve(
        to: CGPoint(x: minX + c3, y: minY + c6),
        control1: CGPoint(x: minX + c5, y: minY + c4),
        control2: CGPoint(x: minX + c4, y: minY + c5)
    )
    path.addCurve(
        to: CGPoint(x: minX + ext, y: minY),
        control1: CGPoint(x: minX + c2, y: minY),
        control2: CGPoint(x: minX + c1, y: minY)
    )
    path.closeSubpath()
    return path
}

func paint(
    _ path: CGPath,
    colors: [CGColor],
    locations: [CGFloat],
    start: CGPoint,
    end: CGPoint
) {
    canvas.saveGState()
    canvas.addPath(path)
    canvas.clip()
    let gradient = CGGradient(
        colorsSpace: colorSpace,
        colors: colors as CFArray,
        locations: locations
    )!
    canvas.drawLinearGradient(
        gradient,
        start: start,
        end: end,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    canvas.restoreGState()
}

// Airy porcelain-to-sky-mist backdrop tile with soft sky rim.
let tile = continuousRoundedRect(CGRect(x: 12, y: 12, width: 104, height: 104), radius: 23.2)
canvas.saveGState()
canvas.setShadow(
    offset: CGSize(width: 0, height: -2.0),
    blur: 4.5,
    color: color(0x0B6BC0, alpha: 0.17)
)
canvas.addPath(tile)
canvas.setFillColor(color(0xF5FAFF))
canvas.fillPath()
canvas.restoreGState()

paint(
    tile,
    colors: [color(0xFAFDFF), color(0xEEF8FF), color(0xD2ECFF)],
    locations: [0.0, 0.52, 1.0],
    start: CGPoint(x: 64, y: 12),
    end: CGPoint(x: 64, y: 116)
)

canvas.saveGState()
canvas.addPath(tile)
canvas.clip()
if let aura = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(0x34ADFF, alpha: 0.17), color(0x34ADFF, alpha: 0.0)] as CFArray,
    locations: [0, 1]
) {
    canvas.drawRadialGradient(
        aura,
        startCenter: CGPoint(x: 64, y: 74),
        startRadius: 6,
        endCenter: CGPoint(x: 64, y: 74),
        endRadius: 56,
        options: []
    )
}
canvas.addPath(tile)
canvas.setLineWidth(1.9)
canvas.setStrokeColor(color(0x7EC9FF, alpha: 0.42))
canvas.strokePath()
canvas.restoreGState()

// Lightweight folder back tab with a continuous S-curve shoulder.
let back = CGMutablePath()
let fx: CGFloat = 32, fy: CGFloat = 40.5, fw: CGFloat = 64, fh: CGFloat = 46.5
let tabCorner: CGFloat = 8.0
let tabEndX = fx + fw * 0.36
let shoulderX = fx + fw * 0.48
let shoulderY = fy + 7.2
back.move(to: CGPoint(x: fx, y: fy + tabCorner))
back.addQuadCurve(to: CGPoint(x: fx + tabCorner, y: fy), control: CGPoint(x: fx, y: fy))
back.addLine(to: CGPoint(x: tabEndX - 3, y: fy))
back.addCurve(
    to: CGPoint(x: shoulderX + 2, y: shoulderY),
    control1: CGPoint(x: tabEndX + 3.5, y: fy),
    control2: CGPoint(x: shoulderX - 3.5, y: shoulderY)
)
back.addLine(to: CGPoint(x: fx + fw - tabCorner, y: shoulderY))
back.addQuadCurve(
    to: CGPoint(x: fx + fw, y: shoulderY + tabCorner),
    control: CGPoint(x: fx + fw, y: shoulderY)
)
back.addLine(to: CGPoint(x: fx + fw, y: fy + fh - tabCorner))
back.addQuadCurve(
    to: CGPoint(x: fx + fw - tabCorner, y: fy + fh),
    control: CGPoint(x: fx + fw, y: fy + fh)
)
back.addLine(to: CGPoint(x: fx + tabCorner, y: fy + fh))
back.addQuadCurve(
    to: CGPoint(x: fx, y: fy + fh - tabCorner),
    control: CGPoint(x: fx, y: fy + fh)
)
back.closeSubpath()

paint(
    back,
    colors: [color(0x9CDCFF), color(0x69C6FF)],
    locations: [0.0, 1.0],
    start: CGPoint(x: 32, y: 40),
    end: CGPoint(x: 88, y: 64)
)

// Floating sky-blue front folder sheet centered on #34ADFF.
let front = continuousRoundedRect(CGRect(x: 32, y: 49.8, width: 64, height: 38.2), radius: 9.5)
canvas.saveGState()
canvas.setShadow(
    offset: CGSize(width: 0, height: -2.8),
    blur: 6.2,
    color: color(0x1690F0, alpha: 0.28)
)
canvas.addPath(front)
canvas.setFillColor(color(0x34ADFF))
canvas.fillPath()
canvas.restoreGState()

paint(
    front,
    colors: [color(0x52BFFF), color(0x34ADFF), color(0x1B96F4)],
    locations: [0.0, 0.48, 1.0],
    start: CGPoint(x: 48, y: 49.8),
    end: CGPoint(x: 80, y: 88)
)

// Subtle top glass specular highlight along the front sheet.
canvas.saveGState()
canvas.addPath(front)
canvas.clip()
canvas.setLineCap(.round)
canvas.setLineWidth(1.3)
canvas.setStrokeColor(color(0xFFFFFF, alpha: 0.58))
canvas.move(to: CGPoint(x: 36, y: 50.5))
canvas.addLine(to: CGPoint(x: 92, y: 50.5))
canvas.strokePath()
canvas.restoreGState()

// Crisp white turn-in arrow representing direct directory jumps.
canvas.setLineCap(.round)
canvas.setLineJoin(.round)
canvas.setLineWidth(3.9)
canvas.setStrokeColor(color(0xFFFFFF, alpha: 0.99))
canvas.move(to: CGPoint(x: 53.5, y: 61.5))
canvas.addLine(to: CGPoint(x: 53.5, y: 65.5))
canvas.addQuadCurve(to: CGPoint(x: 59.0, y: 71.0), control: CGPoint(x: 53.5, y: 71.0))
canvas.addLine(to: CGPoint(x: 74.5, y: 71.0))
canvas.move(to: CGPoint(x: 69.0, y: 65.5))
canvas.addLine(to: CGPoint(x: 74.5, y: 71.0))
canvas.addLine(to: CGPoint(x: 69.0, y: 76.5))
canvas.strokePath()

let destinationURL = URL(fileURLWithPath: CommandLine.arguments[1])
guard let image = canvas.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
        destinationURL as CFURL, UTType.png.identifier as CFString, 1, nil
      ) else { exit(1) }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { exit(1) }
