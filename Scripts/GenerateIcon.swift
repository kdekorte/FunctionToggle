import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: GenerateIcon.swift <iconset-directory>\n", stderr)
    exit(2)
}

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fileManager = FileManager.default
try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

let iconSizes: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func roundedRect(_ rect: CGRect, radius: CGFloat, color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func drawIcon(in context: NSGraphicsContext, pixelSize: Int) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: CGFloat(pixelSize) / 1024, y: CGFloat(pixelSize) / 1024)

    let background = NSBezierPath(roundedRect: CGRect(x: 32, y: 32, width: 960, height: 960), xRadius: 218, yRadius: 218)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.10, green: 0.18, blue: 0.38, alpha: 1),
        NSColor(calibratedRed: 0.055, green: 0.09, blue: 0.22, alpha: 1)
    ])!
    gradient.draw(in: background, angle: 135)

    // Keyboard deck.
    roundedRect(CGRect(x: 112, y: 274, width: 800, height: 438), radius: 72,
                color: NSColor(calibratedRed: 0.82, green: 0.88, blue: 0.98, alpha: 1))
    roundedRect(CGRect(x: 130, y: 292, width: 764, height: 402), radius: 58,
                color: NSColor(calibratedRed: 0.13, green: 0.20, blue: 0.36, alpha: 1))

    // Top row: function-key caps, with a highlighted Fn/function toggle key.
    let topRowX: [CGFloat] = [178, 304, 430, 556, 682, 808]
    for (index, x) in topRowX.enumerated() {
        let isToggle = index == 5
        roundedRect(CGRect(x: x, y: 612, width: 82, height: 48), radius: 14,
                    color: isToggle
                        ? NSColor(calibratedRed: 0.20, green: 0.83, blue: 0.76, alpha: 1)
                        : NSColor(calibratedRed: 0.29, green: 0.38, blue: 0.56, alpha: 1))
        if isToggle {
            // Two opposing strokes suggest switching between key modes.
            NSColor(calibratedRed: 0.045, green: 0.12, blue: 0.20, alpha: 1).setStroke()
            let upper = NSBezierPath()
            upper.lineWidth = 7
            upper.lineCapStyle = .round
            upper.move(to: NSPoint(x: x + 22, y: 641))
            upper.line(to: NSPoint(x: x + 60, y: 641))
            upper.move(to: NSPoint(x: x + 51, y: 650))
            upper.line(to: NSPoint(x: x + 60, y: 641))
            upper.line(to: NSPoint(x: x + 51, y: 632))
            upper.stroke()
            let lower = NSBezierPath()
            lower.lineWidth = 7
            lower.lineCapStyle = .round
            lower.move(to: NSPoint(x: x + 60, y: 625))
            lower.line(to: NSPoint(x: x + 22, y: 625))
            lower.move(to: NSPoint(x: x + 31, y: 634))
            lower.line(to: NSPoint(x: x + 22, y: 625))
            lower.line(to: NSPoint(x: x + 31, y: 616))
            lower.stroke()
        } else {
            roundedRect(CGRect(x: x + 19, y: 626, width: 44, height: 5), radius: 2.5,
                        color: NSColor(calibratedWhite: 0.78, alpha: 0.9))
        }
    }

    // Main key grid.
    let rows: [(CGFloat, Int)] = [(520, 10), (422, 9), (324, 8)]
    for (rowIndex, row) in rows.enumerated() {
        let gap: CGFloat = 13
        let keyWidth: CGFloat = rowIndex == 2 ? 72 : 64
        let count = CGFloat(row.1)
        let total = count * keyWidth + (count - 1) * gap
        let start = (1024 - total) / 2
        for index in 0..<row.1 {
            let x = start + CGFloat(index) * (keyWidth + gap)
            let accent = rowIndex == 2 && index == row.1 - 1
            roundedRect(CGRect(x: x, y: row.0, width: keyWidth, height: 66), radius: 15,
                        color: accent
                            ? NSColor(calibratedRed: 0.55, green: 0.48, blue: 0.97, alpha: 1)
                            : NSColor(calibratedRed: 0.34, green: 0.43, blue: 0.61, alpha: 1))
            roundedRect(CGRect(x: x + 16, y: row.0 + 43, width: keyWidth - 32, height: 5), radius: 2.5,
                        color: NSColor(calibratedWhite: 0.88, alpha: 0.84))
        }
    }

    // A bright Fn key anchors the app's purpose.
    roundedRect(CGRect(x: 164, y: 184, width: 230, height: 68), radius: 24,
                color: NSColor(calibratedRed: 0.20, green: 0.83, blue: 0.76, alpha: 1))
    let fnText = NSString(string: "fn")
    fnText.draw(in: CGRect(x: 236, y: 192, width: 86, height: 54), withAttributes: [
        .font: NSFont.systemFont(ofSize: 48, weight: .bold),
        .foregroundColor: NSColor(calibratedRed: 0.045, green: 0.12, blue: 0.20, alpha: 1)
    ])

    // Small accent indicator at the bottom right.
    roundedRect(CGRect(x: 804, y: 205, width: 92, height: 20), radius: 10,
                color: NSColor(calibratedRed: 0.55, green: 0.48, blue: 0.97, alpha: 1))

    NSGraphicsContext.restoreGraphicsState()
}

for icon in iconSizes {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: icon.pixels,
        pixelsHigh: icon.pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    bitmap.size = NSSize(width: icon.pixels, height: icon.pixels)
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    context.imageInterpolation = .high
    drawIcon(in: context, pixelSize: icon.pixels)

    let destination = outputDirectory.appendingPathComponent(icon.name)
    try bitmap.representation(using: .png, properties: [:])!.write(to: destination)
}