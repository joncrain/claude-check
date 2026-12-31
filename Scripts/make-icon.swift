#!/usr/bin/swift
import AppKit

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath + "/AppIcon.icns"

let iconset = FileManager.default.temporaryDirectory
    .appendingPathComponent("ClaudeCheck-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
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

let background = NSColor(calibratedRed: 0.11, green: 0.42, blue: 0.36, alpha: 1)

func symbol(_ name: String, pointSize: CGFloat, color: NSColor) -> NSImage? {
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
    let sizeConfig = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .bold)
    let colorConfig = NSImage.SymbolConfiguration(paletteColors: [color])
    return base.withSymbolConfiguration(sizeConfig.applying(colorConfig))
}

func render(size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: size, height: size).fill()

    let inset = CGFloat(size) * 0.06
    let path = NSBezierPath(
        roundedRect: NSRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2),
        xRadius: CGFloat(size) * 0.22,
        yRadius: CGFloat(size) * 0.22
    )
    background.setFill()
    path.fill()

    if let shield = symbol("shield.fill", pointSize: CGFloat(size) * 0.50, color: .white) {
        let shieldSize = shield.size
        shield.draw(in: NSRect(
            x: (CGFloat(size) - shieldSize.width) / 2,
            y: (CGFloat(size) - shieldSize.height) / 2,
            width: shieldSize.width,
            height: shieldSize.height
        ))
    }
    if let check = symbol("checkmark", pointSize: CGFloat(size) * 0.22, color: background) {
        let checkSize = check.size
        check.draw(in: NSRect(
            x: (CGFloat(size) - checkSize.width) / 2,
            y: (CGFloat(size) - checkSize.height) / 2 - CGFloat(size) * 0.02,
            width: checkSize.width,
            height: checkSize.height
        ))
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (name, size) in sizes {
    guard let png = render(size: size) else {
        fputs("Could not render \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: iconset.appendingPathComponent(name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output]
try process.run()
process.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
if process.terminationStatus != 0 {
    fputs("iconutil failed\n", stderr)
    exit(process.terminationStatus)
}
