// Run with swift Tools/Icon.swift && iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
import AppKit

let folder = URL(fileURLWithPath: ".build/AppIcon.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func rgb(_ n: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((n>>16)&255)/255, green: CGFloat((n>>8)&255)/255,
            blue: CGFloat(n&255)/255, alpha: 1)
}
func shield() -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: .init(x:512, y:808))
    p.curve(to: .init(x:768,y:709), controlPoint1: .init(x:555,y:808), controlPoint2: .init(x:701,y:717))
    p.curve(to: .init(x:512,y:215), controlPoint1: .init(x:791,y:414), controlPoint2: .init(x:658,y:278))
    p.curve(to: .init(x:256,y:709), controlPoint1: .init(x:366,y:278), controlPoint2: .init(x:233,y:414))
    p.curve(to: .init(x:512,y:808), controlPoint1: .init(x:323,y:717), controlPoint2: .init(x:469,y:808))
    p.close()
    return p
}
for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let px = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil,pixelsWide:px,pixelsHigh:px,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)!
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(px)/1024, y:CGFloat(px)/1024)
        let plate = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:192,yRadius:192)
        ctx.saveGState()
        ctx.setShadow(offset:.init(width:0,height: -CGFloat(px)/54), blur:CGFloat(px)/28,color:rgb(0x082f38).withAlphaComponent(0.33).cgColor)
        rgb(0x102537).setFill()
        plate.fill()
        ctx.restoreGState()
        NSGradient(starting:rgb(0x071829), ending:rgb(0x24516a))!.draw(in:plate,angle:70)
        let badge = shield()
        NSGradient(colors:[rgb(0x12bc95),rgb(0x6cf0be),rgb(0xc1fff1)])!.draw(in:badge,angle:70)
        ctx.saveGState()
        badge.addClip()
        NSColor.white.withAlphaComponent(0.17).setFill()
        NSBezierPath(rect:NSRect(x:0,y:180,width:512,height:660)).fill()
        ctx.restoreGState()
        let check = NSBezierPath()
        check.move(to:.init(x:385,y:526))
        check.line(to:.init(x:476,y:434))
        check.line(to:.init(x:654,y:624))
        check.lineWidth=70
        check.lineCapStyle = .round
        check.lineJoinStyle = .round
        rgb(0x0d3743).setStroke()
        check.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let file="icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(file))
    }
}
