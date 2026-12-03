import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum IconError: Error {
    case missingDestination
    case renderingFailed
    case encodingFailed(URL)
}

func drawIcon(size: Int) throws -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { throw IconError.renderingFailed }

    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: scale)
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)

    let tile = CGRect(x: 80, y: 80, width: 864, height: 864)
    context.setFillColor(gray: 0.35, alpha: 1)
    context.addPath(CGPath(roundedRect: tile, cornerWidth: 194, cornerHeight: 194, transform: nil))
    context.fillPath()

    let keycap = CGRect(x: 239, y: 283, width: 546, height: 468)
    context.setFillColor(gray: 0.27, alpha: 1)
    context.addPath(CGPath(
        roundedRect: keycap.offsetBy(dx: 0, dy: -25), cornerWidth: 123, cornerHeight: 123,
        transform: nil
    ))
    context.fillPath()
    context.setFillColor(gray: 0.96, alpha: 1)
    context.addPath(CGPath(roundedRect: keycap, cornerWidth: 123, cornerHeight: 123, transform: nil))
    context.fillPath()

    context.setStrokeColor(gray: 0.33, alpha: 1)
    context.setLineWidth(size <= 32 ? 51 : 35)
    context.setLineCap(.round)
    context.setLineJoin(.round)

    context.move(to: CGPoint(x: 373, y: 586))
    context.addLine(to: CGPoint(x: 651, y: 586))
    context.move(to: CGPoint(x: 594, y: 643))
    context.addLine(to: CGPoint(x: 651, y: 586))
    context.addLine(to: CGPoint(x: 594, y: 529))

    context.move(to: CGPoint(x: 651, y: 445))
    context.addLine(to: CGPoint(x: 373, y: 445))
    context.move(to: CGPoint(x: 430, y: 388))
    context.addLine(to: CGPoint(x: 373, y: 445))
    context.addLine(to: CGPoint(x: 430, y: 502))
    context.strokePath()

    guard let image = context.makeImage() else { throw IconError.renderingFailed }
    return image
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else { throw IconError.encodingFailed(url) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw IconError.encodingFailed(url) }
}

guard CommandLine.arguments.count == 3 else { throw IconError.missingDestination }
let icon = URL(fileURLWithPath: CommandLine.arguments[1])
let preview = URL(fileURLWithPath: CommandLine.arguments[2])
let sizes = [16, 32, 128, 256, 512]
guard let destination = CGImageDestinationCreateWithURL(
    icon as CFURL, UTType.icns.identifier as CFString, sizes.count, nil
) else { throw IconError.encodingFailed(icon) }
for size in sizes {
    let image = try drawIcon(size: size)
    CGImageDestinationAddImage(destination, image, nil)
    if size == 128 { try writePNG(image, to: preview) }
}
guard CGImageDestinationFinalize(destination) else { throw IconError.encodingFailed(icon) }
