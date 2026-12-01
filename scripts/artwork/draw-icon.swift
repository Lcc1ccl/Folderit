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
                 color: color(0x0A2529, alpha: 0.35))
canvas.addPath(tile)
canvas.setFillColor(color(0x103F43))
canvas.fillPath()
canvas.restoreGState()
paint(tile, from: color(0x25706F), to: color(0x092F36),
      start: CGPoint(x: 28, y: 12), end: CGPoint(x: 89, y: 115))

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
paint(back, from: color(0xDAFBEE), to: color(0x4EA59D),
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
paint(front, from: color(0xE7FFF0), to: color(0x80D6C4),
      start: CGPoint(x: 55, y: 54), end: CGPoint(x: 71, y: 91))

// One turn into a directory. Rounded joins match the fold at the leading edge.
canvas.setLineCap(.round)
canvas.setLineJoin(.round)
canvas.setLineWidth(4.8)
canvas.setStrokeColor(color(0x155651))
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
