import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

let canvasSize = 1024
let canvasRect = CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize)
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

guard let context = CGContext(
    data: nil,
    width: canvasSize,
    height: canvasSize,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: bitmapInfo.rawValue
) else {
    fatalError("Could not create the app icon bitmap.")
}

context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)
context.setFillColor(CGColor(red: 0.65, green: 0.90, blue: 0.76, alpha: 1))
context.fill(canvasRect)

let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 690, nil)
let textColor = CGColor(red: 0.08, green: 0.19, blue: 0.12, alpha: 1)
let attributes: [NSAttributedString.Key: Any] = [
    NSAttributedString.Key(kCTFontAttributeName as String): font,
    NSAttributedString.Key(kCTForegroundColorAttributeName as String): textColor
]
let line = CTLineCreateWithAttributedString(NSAttributedString(string: "C", attributes: attributes))
let textBounds = CTLineGetBoundsWithOptions(line, [])
context.textPosition = CGPoint(
    x: (CGFloat(canvasSize) - textBounds.width) / 2 - textBounds.minX,
    y: (CGFloat(canvasSize) - textBounds.height) / 2 - textBounds.minY
)
CTLineDraw(line, context)

let scriptURL = URL(fileURLWithPath: #filePath)
let projectRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let outputURL = projectRoot
    .appending(path: "C/Assets.xcassets/AppIcon.appiconset/AppIcon.png")

guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Could not create the app icon PNG at \(outputURL.path).")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else {
    fatalError("Could not write the app icon PNG at \(outputURL.path).")
}
print("Wrote \(outputURL.path)")
