// Draws the 1024x1024 app icon: a printer with a color-striped page.
// Usage: swift icon.swift out.png

import AppKit

let size = 1024
guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: swift icon.swift out.png\n".data(using: .utf8)!)
    exit(2)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func withShadow(_ offsetY: CGFloat, _ blur: CGFloat, _ alpha: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: offsetY)
    shadow.shadowBlurRadius = blur
    shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

// Icon tile (macOS grid: 824pt body inside the 1024 canvas).
let tile = rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 185)
withShadow(-10, 24, 0.28) { color(0xEEF1F5).setFill(); tile.fill() }
NSGradient(starting: color(0xFBFCFD), ending: color(0xDCE1E8))!.draw(in: tile, angle: -90)

// Paper feeding in at the back.
let inPaper = NSRect(x: 342, y: 560, width: 340, height: 220)
withShadow(-4, 10, 0.18) { NSColor.white.setFill(); rounded(inPaper, 14).fill() }

// Printer body.
let body = rounded(NSRect(x: 218, y: 368, width: 588, height: 262), 64)
withShadow(-14, 30, 0.35) { color(0x2B2F36).setFill(); body.fill() }
NSGradient(starting: color(0x454B55), ending: color(0x23262C))!.draw(in: body, angle: -90)

// Top highlight and output slot.
color(0xFFFFFF, 0.10).setFill()
rounded(NSRect(x: 250, y: 588, width: 524, height: 16), 8).fill()
color(0x111317).setFill()
rounded(NSRect(x: 300, y: 436, width: 424, height: 22), 11).fill()

// Ink tank windows on the front left: cyan, magenta, yellow, black.
let inks: [UInt32] = [0x00B4E6, 0xE6007E, 0xFFD400, 0x101010]
for (index, ink) in inks.enumerated() {
    let rect = NSRect(x: 262 + CGFloat(index) * 30, y: 498, width: 20, height: 64)
    color(0xFFFFFF, 0.16).setFill()
    rounded(rect.insetBy(dx: -3, dy: -3), 9).fill()
    color(ink).setFill()
    rounded(NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.7), 7).fill()
}

// Power light.
color(0x34C759).setFill()
NSBezierPath(ovalIn: NSRect(x: 724, y: 514, width: 30, height: 30)).fill()

// Printed page coming out the front, with color stripes.
let page = NSRect(x: 322, y: 196, width: 380, height: 256)
withShadow(-8, 18, 0.25) { NSColor.white.setFill(); rounded(page, 16).fill() }
let stripes: [UInt32] = [0x00B4E6, 0xE6007E, 0xFFD400]
for (index, stripe) in stripes.enumerated() {
    color(stripe).setFill()
    rounded(NSRect(x: 362, y: 360 - CGFloat(index) * 52, width: 300, height: 34), 17).fill()
}

NSGraphicsContext.restoreGraphicsState()
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
