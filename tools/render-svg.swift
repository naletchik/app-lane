// Renders an SVG to a square PNG with AppKit (macOS 14+): render-svg IN.svg OUT.png SIZE [POINTS]
// POINTS (optional) stores the size in points, e.g. 36 px at 18 pt is a Retina menu bar icon (144 dpi).
import AppKit
let a = CommandLine.arguments  // render.swift in.svg out.png size
guard let img = NSImage(contentsOf: URL(fileURLWithPath: a[1])) else { fputs("cannot load svg\n", stderr); exit(1) }
let s = Int(a[3])!
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: s, pixelsHigh: s, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high
img.draw(in: NSRect(x: 0, y: 0, width: s, height: s))
NSGraphicsContext.restoreGraphicsState()
if a.count > 4, let p = Double(a[4]) { rep.size = NSSize(width: p, height: p) }
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
