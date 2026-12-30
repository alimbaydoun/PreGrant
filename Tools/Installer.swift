import AppKit

// Finder places the two live icons over this 640 x 320 point background.
let image = NSImage(size: NSSize(width: 640, height: 320))
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 640,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = image.size
let context = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = context
let ink = NSColor(srgbRed: 0.085, green: 0.135, blue: 0.20, alpha: 1)
let secondary = NSColor(srgbRed: 0.25, green: 0.30, blue: 0.37, alpha: 1)
let blue = NSColor(srgbRed: 0.08, green: 0.38, blue: 0.77, alpha: 1)
NSColor(srgbRed: 0.945, green: 0.958, blue: 0.978, alpha: 1).setFill()
NSRect(origin: .zero, size: image.size).fill()
func label(_ text: String, _ top: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) {
    let string = NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    let bounds = string.size()
    precondition(bounds.width < 610)
    string.draw(at: NSPoint(x: (640 - bounds.width)/2, y: 320 - top - bounds.height))
}
label("Install PreGrant", 24, 25, .bold, ink)
label("Drag PreGrant to Applications, then open it from there.", 60, 15, .regular, secondary)
let arrow = NSBezierPath()
arrow.lineWidth = 4
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: .init(x: 291, y: 162))
arrow.line(to: .init(x: 349, y: 162))
arrow.move(to: .init(x: 335, y: 176))
arrow.line(to: .init(x: 349, y: 162))
arrow.line(to: .init(x: 335, y: 148))
blue.setStroke()
arrow.stroke()
NSGraphicsContext.current = nil
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
