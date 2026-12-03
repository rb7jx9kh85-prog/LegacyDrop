import AppKit
import Foundation

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (pointSize, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let size = pointSize * scale
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let background = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: CGFloat(size) * 0.22, yRadius: CGFloat(size) * 0.22)
    NSGradient(starting: NSColor(calibratedRed: 0.21, green: 0.66, blue: 0.98, alpha: 1), ending: NSColor(calibratedRed: 0.04, green: 0.25, blue: 0.59, alpha: 1))!.draw(in: background, angle: -90)
    NSColor.white.setStroke()
    for radius in [0.20, 0.32] {
        let ring = NSBezierPath(ovalIn: NSRect(x: CGFloat(size) * (0.5-radius), y: CGFloat(size) * (0.5-radius), width: CGFloat(size) * radius * 2, height: CGFloat(size) * radius * 2))
        ring.lineWidth = max(1, CGFloat(size) * 0.035)
        ring.stroke()
    }
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: CGFloat(size) * 0.445, y: CGFloat(size) * 0.445, width: CGFloat(size) * 0.11, height: CGFloat(size) * 0.11)).fill()
    image.unlockFocus()
    let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
    let name = "icon_\(pointSize)x\(pointSize)\(scale == 2 ? "@2x" : "").png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
}
