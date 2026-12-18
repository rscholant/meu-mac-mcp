// Draws the Meu Mac MCP application icon and writes Native/Resources/AppIcon.icns.
//
//   swift Scripts/make-app-icon.swift
//
// The icon is drawn entirely by this script, so it has no other source asset. Rerun it after
// changing the drawing and commit the regenerated AppIcon.icns.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let tileTop = CGColor(srgbRed: 0.09, green: 0.19, blue: 0.27, alpha: 1)
let tileBottom = CGColor(srgbRed: 0.05, green: 0.37, blue: 0.37, alpha: 1)
let displayColor = CGColor(srgbRed: 0.55, green: 0.96, blue: 0.80, alpha: 1)
let cursorColor = CGColor(srgbRed: 1, green: 0.55, blue: 0.38, alpha: 1)

/// A superellipse with the proportions of a macOS app-icon tile.
func tilePath(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let n: CGFloat = 5
    let cx = rect.midX, cy = rect.midY, a = rect.width / 2, b = rect.height / 2
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = cy + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
    }
    path.closeSubpath()
    return path
}

func cursorPath() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 64, y: 43))
    for point in [(91, 63), (78, 66), (85, 76), (78, 81), (70, 70), (63, 78)] {
        p.addLine(to: CGPoint(x: point.0, y: point.1))
    }
    p.closeSubpath()
    return p
}

func drawIcon(pixels: Int) -> CGImage {
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(pixels) / 1024
    // Draw in a 1024-point, top-left-origin space.
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: s, y: -s)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tileShape = tilePath(in: tile)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: CGColor(gray: 0, alpha: 0.16))
    ctx.addPath(tileShape)
    ctx.setFillColor(tileBottom)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tileShape)
    ctx.clip()
    let tileGradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [tileTop, tileBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(tileGradient, start: CGPoint(x: 0, y: tile.minY), end: CGPoint(x: 0, y: tile.maxY), options: [])

    ctx.saveGState()
    ctx.translateBy(x: tile.minX, y: tile.minY)
    ctx.scaleBy(x: tile.width / 128, y: tile.height / 128)
    ctx.setStrokeColor(displayColor)
    ctx.setLineWidth(6)
    ctx.setLineCap(.round)
    ctx.addPath(CGPath(roundedRect: CGRect(x: 20, y: 28, width: 88, height: 60), cornerWidth: 10, cornerHeight: 10, transform: nil))
    ctx.strokePath()
    ctx.move(to: CGPoint(x: 64, y: 89))
    ctx.addLine(to: CGPoint(x: 64, y: 101))
    ctx.move(to: CGPoint(x: 48, y: 102))
    ctx.addLine(to: CGPoint(x: 80, y: 102))
    ctx.strokePath()
    ctx.addPath(cursorPath())
    ctx.setFillColor(cursorColor)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.restoreGState()

    ctx.addPath(tileShape)
    ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.10))
    ctx.setLineWidth(2)
    ctx.strokePath()

    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let output = root.appendingPathComponent("Native/Resources/AppIcon.icns")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("MeuMacIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

for points in [16, 32, 128, 256, 512] {
    try writePNG(drawIcon(pixels: points), to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try writePNG(drawIcon(pixels: points * 2), to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
if let preview = ProcessInfo.processInfo.environment["FOOTBRIDGE_ICON_PREVIEW"] {
    try writePNG(drawIcon(pixels: 1024), to: URL(fileURLWithPath: preview))
}

try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", output.path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
    FileHandle.standardError.write("iconutil failed\n".data(using: .utf8)!)
    exit(1)
}
print("Wrote \(output.path)")
