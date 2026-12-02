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
let canvas = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                       bytesPerRow: pixels * 4, space: colorSpace,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
canvas.scaleBy(x: 8, y: 8)
canvas.translateBy(x: 0, y: 128)
canvas.scaleBy(x: 1, y: -1)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func paint(_ path: CGPath, from first: CGColor, to last: CGColor, start: CGPoint, end: CGPoint) {
    canvas.saveGState()
    canvas.addPath(path)
    canvas.clip()
    let gradient = CGGradient(colorsSpace: colorSpace, colors: [first, last] as CFArray,
                              locations: [0, 1])!
    canvas.drawLinearGradient(gradient, start: start, end: end,
                              options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    canvas.restoreGState()
}

let tile = CGPath(roundedRect: CGRect(x: 12, y: 11, width: 104, height: 104),
                  cornerWidth: 24, cornerHeight: 24, transform: nil)
canvas.saveGState()
canvas.setShadow(offset: CGSize(width: 0, height: -1.4), blur: 2.5,
                 color: color(0x171928, alpha: 0.35))
canvas.addPath(tile)
canvas.setFillColor(color(0x303C81))
canvas.fillPath()
canvas.restoreGState()
paint(tile, from: color(0x465BC4), to: color(0x20264B),
      start: CGPoint(x: 28, y: 12), end: CGPoint(x: 89, y: 115))

// Soft top radial glow and glass rim to give the backdrop tile macOS 27 depth.
canvas.saveGState()
canvas.addPath(tile)
canvas.clip()
if let glow = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(0xFFFFFF, alpha: 0.24), color(0xFFFFFF, alpha: 0.0)] as CFArray,
    locations: [0, 1]
) {
    canvas.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: 42, y: 22), startRadius: 0,
        endCenter: CGPoint(x: 42, y: 22), endRadius: 72,
        options: []
    )
}
canvas.addPath(tile)
canvas.setLineWidth(2.4)
canvas.setStrokeColor(color(0xFFFFFF, alpha: 0.26))
canvas.strokePath()
canvas.restoreGState()

// The raised back tab and folded front edge keep the folder legible at Finder's smallest size.
let back = CGMutablePath()
back.move(to: CGPoint(x: 32, y: 46))
back.addQuadCurve(to: CGPoint(x: 39, y: 39), control: CGPoint(x: 32, y: 39))
back.addLine(to: CGPoint(x: 52, y: 39))
back.addQuadCurve(to: CGPoint(x: 58, y: 42), control: CGPoint(x: 56, y: 39))
back.addLine(to: CGPoint(x: 63, y: 47))
back.addLine(to: CGPoint(x: 88, y: 47))
back.addQuadCurve(to: CGPoint(x: 95, y: 54), control: CGPoint(x: 95, y: 47))
back.addLine(to: CGPoint(x: 95, y: 80))
back.addQuadCurve(to: CGPoint(x: 85, y: 90), control: CGPoint(x: 95, y: 90))
back.addLine(to: CGPoint(x: 41, y: 90))
back.addQuadCurve(to: CGPoint(x: 32, y: 81), control: CGPoint(x: 32, y: 90))
back.closeSubpath()
paint(back, from: color(0xDFE4FF), to: color(0x7786D1),
      start: CGPoint(x: 37, y: 38), end: CGPoint(x: 78, y: 72))

let front = CGMutablePath()
front.move(to: CGPoint(x: 33, y: 80))
front.addLine(to: CGPoint(x: 38, y: 59))
front.addQuadCurve(to: CGPoint(x: 46, y: 53), control: CGPoint(x: 39, y: 53))
front.addLine(to: CGPoint(x: 94, y: 53))
front.addQuadCurve(to: CGPoint(x: 99, y: 60), control: CGPoint(x: 101, y: 53))
front.addLine(to: CGPoint(x: 93, y: 83))
front.addQuadCurve(to: CGPoint(x: 84, y: 90), control: CGPoint(x: 91, y: 90))
front.addLine(to: CGPoint(x: 41, y: 90))
front.addQuadCurve(to: CGPoint(x: 33, y: 80), control: CGPoint(x: 31, y: 90))
front.closeSubpath()
canvas.saveGState()
canvas.setShadow(offset: CGSize(width: 0, height: -2.0), blur: 3.4,
                 color: color(0x161D46, alpha: 0.34))
canvas.addPath(front)
canvas.setFillColor(color(0xC5CEFF))
canvas.fillPath()
canvas.restoreGState()
paint(front, from: color(0xF6F7FF), to: color(0x9EAEFF),
      start: CGPoint(x: 55, y: 54), end: CGPoint(x: 71, y: 91))

// Specular top edge along the front glass plate.
canvas.saveGState()
canvas.addPath(front)
canvas.clip()
canvas.setLineCap(.round)
canvas.setLineWidth(2.0)
canvas.setStrokeColor(color(0xFFFFFF, alpha: 0.72))
canvas.move(to: CGPoint(x: 40, y: 55))
canvas.addQuadCurve(to: CGPoint(x: 46, y: 53.5), control: CGPoint(x: 41, y: 53.5))
canvas.addLine(to: CGPoint(x: 94, y: 53.5))
canvas.strokePath()
canvas.restoreGState()

// One turn into a directory. Rounded joins match the fold at the leading edge.
canvas.setLineCap(.round)
canvas.setLineJoin(.round)
canvas.setLineWidth(4.8)
canvas.setStrokeColor(color(0xFFFFFF, alpha: 0.55))
canvas.move(to: CGPoint(x: 52, y: 66.2))
canvas.addLine(to: CGPoint(x: 52, y: 71.2))
canvas.addQuadCurve(to: CGPoint(x: 57, y: 76.2), control: CGPoint(x: 52, y: 76.2))
canvas.addLine(to: CGPoint(x: 77, y: 76.2))
canvas.addLine(to: CGPoint(x: 70, y: 69.2))
canvas.move(to: CGPoint(x: 77, y: 76.2))
canvas.addLine(to: CGPoint(x: 70, y: 83.2))
canvas.strokePath()
canvas.setStrokeColor(color(0x35479B))
canvas.move(to: CGPoint(x: 52, y: 65))
canvas.addLine(to: CGPoint(x: 52, y: 70))
canvas.addQuadCurve(to: CGPoint(x: 57, y: 75), control: CGPoint(x: 52, y: 75))
canvas.addLine(to: CGPoint(x: 77, y: 75))
canvas.addLine(to: CGPoint(x: 70, y: 68))
canvas.move(to: CGPoint(x: 77, y: 75))
canvas.addLine(to: CGPoint(x: 70, y: 82))
canvas.strokePath()

let destinationURL = URL(fileURLWithPath: CommandLine.arguments[1])
guard let image = canvas.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
        destinationURL as CFURL, UTType.png.identifier as CFString, 1, nil
      ) else { exit(1) }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { exit(1) }
