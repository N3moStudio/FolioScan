import AppKit

let pixels = 1024
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
    bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
}
let ink = NSColor(srgbRed: 0.02, green: 0.14, blue: 0.22, alpha: 1)
let mint = NSColor(srgbRed: 0.17, green: 0.92, blue: 0.76, alpha: 1)
block(0,0,1024,1024,0,ink)
block(270,188,484,648,65,.white)
block(347,664,330,39,19,ink)
block(347,577,230,39,19,ink)
block(347,315,280,39,19,ink)
block(130,429,764,77,38,ink)
block(130,444,764,47,23,mint)
let output = URL(fileURLWithPath: "Sources/Assets.xcassets/AppIcon.appiconset/Icon.png")
try bitmap.representation(using: .png, properties: [:])!.write(to: output)
