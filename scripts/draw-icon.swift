import AppKit
import Foundation

let output = CommandLine.arguments[1]
for (size, name) in [(57, "Icon.png"), (114, "Icon@2x.png"), (72, "Icon-72.png"), (144, "Icon-72@2x.png")] {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let background = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: CGFloat(size) * 0.2, yRadius: CGFloat(size) * 0.2)
    NSGradient(starting: NSColor(calibratedRed: 0.15, green: 0.56, blue: 0.94, alpha: 1), ending: NSColor(calibratedRed: 0.03, green: 0.26, blue: 0.62, alpha: 1))!.draw(in: background, angle: -90)
    NSColor.white.setStroke()
    for radius in [0.19, 0.32] {
        let path = NSBezierPath(ovalIn: NSRect(x: CGFloat(size) * (0.5-radius), y: CGFloat(size) * (0.5-radius), width: CGFloat(size) * radius * 2, height: CGFloat(size) * radius * 2))
        path.lineWidth = CGFloat(size) * 0.035
        path.stroke()
    }
    let dot = NSBezierPath(ovalIn: NSRect(x: CGFloat(size) * 0.44, y: CGFloat(size) * 0.44, width: CGFloat(size) * 0.12, height: CGFloat(size) * 0.12))
    NSColor.white.setFill()
    dot.fill()
    image.unlockFocus()
    let representation = NSBitmapImageRep(data: image.tiffRepresentation!)!
    let png = representation.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: output).appendingPathComponent(name))
}
