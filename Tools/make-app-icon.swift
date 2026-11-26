// Renders hjkl's app icons into an asset catalog icon set.
//
//   swift Tools/make-app-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset
//
// The icon is the arrow-key cluster (an inverted T), but the keycaps carry Vim's arrow keys:
// k on top, h j l below. j — "next story", the key you press most — is Hacker News orange.
// Writes the iOS icon (any, dark, tinted), all macOS sizes and Contents.json.

import AppKit
import Foundation
import ImageIO

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

enum Variant {
    case light, dark, tinted
}

struct Palette {
    var backgroundTop: NSColor
    var backgroundBottom: NSColor
    var keySkirt: NSColor
    var keyTopHigh: NSColor
    var keyTopLow: NSColor
    var legend: NSColor
    var accentSkirt: NSColor
    var accentTopHigh: NSColor
    var accentTopLow: NSColor
    var accentLegend: NSColor
    var glow: NSColor

    static func of(_ variant: Variant) -> Palette {
        func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
            NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        }
        switch variant {
        case .light:
            return Palette(
                backgroundTop: rgb(0x34343A), backgroundBottom: rgb(0x121214),
                keySkirt: rgb(0x26262B), keyTopHigh: rgb(0x5E5E67), keyTopLow: rgb(0x44444B), legend: rgb(0xF4F4F6),
                accentSkirt: rgb(0xB84A00), accentTopHigh: rgb(0xFF9447), accentTopLow: rgb(0xFF6600), accentLegend: rgb(0xFFFFFF),
                glow: rgb(0xFF6600, 0.35)
            )
        case .dark:
            return Palette(
                backgroundTop: rgb(0x1C1C1F), backgroundBottom: rgb(0x050506),
                keySkirt: rgb(0x1A1A1D), keyTopHigh: rgb(0x3E3E45), keyTopLow: rgb(0x2C2C31), legend: rgb(0xD8D8DC),
                accentSkirt: rgb(0x9A3E00), accentTopHigh: rgb(0xFF8A3D), accentTopLow: rgb(0xF05F00), accentLegend: rgb(0xFFFFFF),
                glow: rgb(0xFF6600, 0.28)
            )
        case .tinted:
            // Tinted icons are grayscale; the system colours them.
            return Palette(
                backgroundTop: rgb(0x000000), backgroundBottom: rgb(0x000000),
                keySkirt: rgb(0x3A3A3A), keyTopHigh: rgb(0x6A6A6A), keyTopLow: rgb(0x555555), legend: rgb(0xFFFFFF),
                accentSkirt: rgb(0xBDBDBD), accentTopHigh: rgb(0xFFFFFF), accentTopLow: rgb(0xEDEDED), accentLegend: rgb(0x000000),
                glow: rgb(0xFFFFFF, 0.12)
            )
        }
    }
}

/// Draws the artwork into a square of `side` points at the origin.
func drawArtwork(side: CGFloat, palette: Palette, in context: CGContext) {
    let scale = side / 1024
    context.saveGState()
    context.scaleBy(x: scale, y: scale)

    // Background (AppKit's y axis points up).
    let background = NSGradient(starting: palette.backgroundTop, ending: palette.backgroundBottom)!
    background.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), angle: -90)

    let key: CGFloat = 252
    let gap: CGFloat = 24
    let rowWidth = key * 3 + gap * 2
    let left = (1024 - rowWidth) / 2
    let bottom = (1024 - (key * 2 + gap)) / 2 - 6
    let keys: [(String, String, CGPoint, Bool)] = [
        ("k", "↑", CGPoint(x: left + key + gap, y: bottom + key + gap), false),
        ("h", "←", CGPoint(x: left, y: bottom), false),
        ("j", "↓", CGPoint(x: left + key + gap, y: bottom), true),
        ("l", "→", CGPoint(x: left + (key + gap) * 2, y: bottom), false),
    ]

    // A soft orange glow under the j key.
    let jCenter = CGPoint(x: left + key + gap + key / 2, y: bottom + key / 2)
    let glow = NSGradient(colors: [palette.glow, palette.glow.withAlphaComponent(0)])!
    glow.draw(fromCenter: jCenter, radius: 0, toCenter: jCenter, radius: 420, options: [])

    for (letter, arrow, origin, isAccent) in keys {
        drawKey(letter: letter, arrow: arrow, at: origin, size: key, accent: isAccent, palette: palette)
    }
    context.restoreGState()
}

func drawKey(letter: String, arrow: String, at origin: CGPoint, size: CGFloat, accent: Bool, palette: Palette) {
    let skirtRect = NSRect(x: origin.x, y: origin.y, width: size, height: size)
    let skirtColor = accent ? palette.accentSkirt : palette.keySkirt

    // Drop shadow.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
    shadow.shadowBlurRadius = 30
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.set()
    skirtColor.setFill()
    NSBezierPath(roundedRect: skirtRect, xRadius: 52, yRadius: 52).fill()
    NSGraphicsContext.restoreGraphicsState()

    // The key's top surface: inset, a bit higher than the centre, like a real keycap.
    let top = NSRect(x: origin.x + 20, y: origin.y + 36, width: size - 40, height: size - 54)
    let topPath = NSBezierPath(roundedRect: top, xRadius: 40, yRadius: 40)
    let topGradient = NSGradient(
        starting: accent ? palette.accentTopHigh : palette.keyTopHigh,
        ending: accent ? palette.accentTopLow : palette.keyTopLow
    )!
    topGradient.draw(in: topPath, angle: -90)

    // A thin highlight along the top edge of the surface.
    NSColor.white.withAlphaComponent(accent ? 0.35 : 0.18).setStroke()
    let rim = NSBezierPath(roundedRect: top.insetBy(dx: 1.5, dy: 1.5), xRadius: 38, yRadius: 38)
    rim.lineWidth = 3
    rim.stroke()

    // Legend: the Vim letter, and the arrow it stands for.
    let legendColor = accent ? palette.accentLegend : palette.legend
    let letterFont = roundedFont(size: 136, weight: .bold)
    let letterText = NSAttributedString(string: letter, attributes: [.font: letterFont, .foregroundColor: legendColor])
    let letterSize = letterText.size()
    letterText.draw(at: CGPoint(x: top.midX - letterSize.width / 2, y: top.midY - letterSize.height / 2 - 4))

    // The arrow sits in the top-right corner, like a second legend on a real keycap.
    let arrowFont = roundedFont(size: 42, weight: .heavy)
    let arrowText = NSAttributedString(string: arrow, attributes: [.font: arrowFont, .foregroundColor: legendColor.withAlphaComponent(0.72)])
    let arrowSize = arrowText.size()
    arrowText.draw(at: CGPoint(x: top.maxX - arrowSize.width - 24, y: top.maxY - arrowSize.height - 16))
}

func roundedFont(size: CGFloat, weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded) else {
        return base
    }
    return NSFont(descriptor: descriptor, size: size) ?? base
}

/// Renders a PNG. iOS icons are full-bleed squares (the system masks them); macOS icons carry
/// their own rounded shape with transparent margins, per the macOS icon grid.
func render(pixels: Int, variant: Variant, mac: Bool) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixels, height: pixels)
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    let side = CGFloat(pixels)
    context.clear(CGRect(x: 0, y: 0, width: side, height: side))
    let palette = Palette.of(variant)

    if mac {
        let inset = side * 100 / 1024
        let body = CGRect(x: inset, y: inset + side * 6 / 1024, width: side - inset * 2, height: side - inset * 2)
        let radius = body.width * 0.225
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = side * 20 / 1024
        shadow.shadowOffset = NSSize(width: 0, height: -side * 8 / 1024)
        shadow.set()
        NSColor.black.setFill()
        NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius).fill()
        NSGraphicsContext.restoreGraphicsState()
        context.saveGState()
        NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius).addClip()
        context.translateBy(x: body.minX, y: body.minY)
        drawArtwork(side: body.width, palette: palette, in: context)
        context.restoreGState()
    } else {
        drawArtwork(side: side, palette: palette, in: context)
    }
    NSGraphicsContext.restoreGraphicsState()
    return mac ? rep.representation(using: .png, properties: [:])! : opaquePNG(rep.cgImage!)
}

/// App Store Connect rejects an iOS app icon with an alpha channel, so iOS icons are written as
/// plain RGB.
func opaquePNG(_ image: CGImage) -> Data {
    let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

func write(_ data: Data, _ name: String) throws {
    try data.write(to: outputDirectory.appendingPathComponent(name))
    print("wrote \(name)")
}

var images: [[String: Any]] = []

try write(render(pixels: 1024, variant: .light, mac: false), "AppIcon-iOS.png")
try write(render(pixels: 1024, variant: .dark, mac: false), "AppIcon-iOS-dark.png")
try write(render(pixels: 1024, variant: .tinted, mac: false), "AppIcon-iOS-tinted.png")
images.append(["filename": "AppIcon-iOS.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"])
images.append([
    "appearances": [["appearance": "luminosity", "value": "dark"]],
    "filename": "AppIcon-iOS-dark.png", "idiom": "universal", "platform": "ios", "size": "1024x1024",
])
images.append([
    "appearances": [["appearance": "luminosity", "value": "tinted"]],
    "filename": "AppIcon-iOS-tinted.png", "idiom": "universal", "platform": "ios", "size": "1024x1024",
])

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "AppIcon-mac-\(points)@\(scale)x.png"
        try write(render(pixels: points * scale, variant: .light, mac: true), name)
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
    }
}

let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outputDirectory.appendingPathComponent("Contents.json"))
print("wrote Contents.json")
