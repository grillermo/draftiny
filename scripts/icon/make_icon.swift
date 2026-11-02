// Draws Draftiny's 1024 px app icon: a sheet with a few lines of "text" and a
// caret at the end of the last one -- the app's one promise.
// Run: swift scripts/icon/make_icon.swift Draftiny/Assets.xcassets/AppIcon.appiconset/AppIcon.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
// Opaque bitmap (noneSkipLast): icons with an alpha channel are rejected.
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

// Background: warm paper. iOS masks the corners itself; the icon must be opaque.
ctx.setFillColor(rgb(0xF6F1E7)); ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// Lines of text (CoreGraphics origin is bottom-left).
let ink = rgb(0x2B2B2E)
let left: CGFloat = 200, lineH: CGFloat = 58
let lines: [(y: CGFloat, w: CGFloat)] = [(700, 624), (580, 560), (460, 600), (340, 300)]
ctx.setFillColor(ink.copy(alpha: 0.22)!)
for l in lines {
    ctx.addPath(CGPath(roundedRect: CGRect(x: left, y: l.y, width: l.w, height: lineH),
                       cornerWidth: lineH / 2, cornerHeight: lineH / 2, transform: nil))
}
ctx.fillPath()

// The caret, just past the last line.
let last = lines.last!
ctx.setFillColor(rgb(0x1E6FE8))
ctx.addPath(CGPath(roundedRect: CGRect(x: left + last.w + 36, y: last.y - 34, width: 30, height: lineH + 68),
                   cornerWidth: 15, cornerHeight: 15, transform: nil))
ctx.fillPath()

let url = URL(fileURLWithPath: out) as CFURL
let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest), "could not write \(out)")
print("wrote \(out)")
