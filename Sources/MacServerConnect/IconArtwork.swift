import AppKit

/// The approved artwork uses a top-left origin, matching the design's canvas coordinates.
enum IconArtwork {
    private static func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((hex >> 16) & 0xff) / 255,
                green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }

    private static func rounded(_ context: CGContext, _ rect: CGRect, radius: CGFloat,
                                fill: CGColor? = nil, stroke: CGColor? = nil, width: CGFloat = 1) {
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        if let fill { context.setFillColor(fill) }
        if let stroke { context.setStrokeColor(stroke); context.setLineWidth(width) }
        context.drawPath(using: fill == nil ? .stroke : (stroke == nil ? .fill : .fillStroke))
    }

    private static func gradient(_ context: CGContext, rect: CGRect, radius: CGFloat,
                                 from: CGPoint, to: CGPoint, colors: [CGColor]) {
        context.saveGState()
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    private static func circle(_ context: CGContext, x: CGFloat, y: CGFloat, radius: CGFloat, fill: CGColor) {
        context.setFillColor(fill)
        context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private static func arrow(_ context: CGContext, start: CGFloat, tip: CGFloat, shoulder: CGFloat,
                              center: CGFloat, rise: CGFloat, width: CGFloat, ink: CGColor) {
        context.setStrokeColor(ink)
        context.setLineWidth(width)
        context.setLineCap(.butt)
        context.move(to: CGPoint(x: start, y: center))
        context.addLine(to: CGPoint(x: shoulder + width / 3, y: center))
        context.strokePath()
        context.setFillColor(ink)
        context.move(to: CGPoint(x: shoulder, y: center - rise))
        context.addLine(to: CGPoint(x: tip, y: center))
        context.addLine(to: CGPoint(x: shoulder, y: center + rise))
        context.closePath()
        context.fillPath()
    }

    private static func bay(_ context: CGContext, x: CGFloat, y: CGFloat, width: CGFloat, light: Bool) {
        let rect = CGRect(x: x, y: y, width: width, height: 16)
        rounded(context, rect.offsetBy(dx: 0, dy: 2), radius: 4, fill: color(0x0a151c, alpha: 144.0 / 255))
        gradient(context, rect: rect, radius: 4, from: CGPoint(x: x, y: y),
                 to: CGPoint(x: x, y: y + 16), colors: [color(0xf4fafc), color(0xbccbd3)])
        rounded(context, rect, radius: 4, stroke: color(0xffffff, alpha: 160.0 / 255), width: 0.7)
        rounded(context, CGRect(x: x + 5, y: y + 5.8, width: min(width / 2, 20), height: 4.4),
                radius: 2, fill: color(0x394b56))
        if light {
            circle(context, x: x + width - 8, y: y + 8, radius: 2.6, fill: color(0x3b5d59))
            circle(context, x: x + width - 8, y: y + 7.85, radius: 1.65, fill: color(0x99efd5))
        }
    }

    static func drawAppIcon(in context: CGContext, size: CGFloat) {
        context.saveGState()
        context.scaleBy(x: size / 128, y: size / 128)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -5), blur: 12, color: color(0x332b24, alpha: 96.0 / 255))
        rounded(context, CGRect(x: 14, y: 12, width: 100, height: 100), radius: 23, fill: color(0x284e70))
        context.restoreGState()
        gradient(context, rect: CGRect(x: 14, y: 12, width: 100, height: 100), radius: 23,
                 from: CGPoint(x: 22, y: 13), to: CGPoint(x: 105, y: 113),
                 colors: [color(0x5183aa), color(0x284e70), color(0x142938)])
        rounded(context, CGRect(x: 14.4, y: 12.4, width: 99.2, height: 99.2), radius: 22.6,
                stroke: color(0xffffff, alpha: 84.0 / 255), width: 0.8)
        rounded(context, CGRect(x: 16, y: 14, width: 96, height: 96), radius: 21,
                stroke: color(0xffffff, alpha: 24.0 / 255), width: 0.7)
        bay(context, x: 34, y: 40, width: 58, light: true)
        bay(context, x: 34, y: 63, width: 29, light: false)
        arrow(context, start: 67, tip: 92, shoulder: 81.62, center: 71, rise: 6.2, width: 3.6, ink: color(0x93efd7))
        context.restoreGState()
    }

    static func menuImage() -> NSImage {
        let size = NSSize(width: 22, height: 22)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            context.translateBy(x: rect.minX, y: rect.minY)
            context.scaleBy(x: rect.width / 24, y: rect.height / 24)
            let ink = color(0x000000)
            rounded(context, CGRect(x: 3.4, y: 5.9, width: 14.3, height: 4.6), radius: 1.2, stroke: ink, width: 1.45)
            rounded(context, CGRect(x: 3.4, y: 12.6, width: 7.1, height: 4.4), radius: 1.2, stroke: ink, width: 1.45)
            circle(context, x: 6, y: 8.2, radius: 0.71, fill: ink)
            arrow(context, start: 12.8, tip: 18.425, shoulder: 16.1, center: 14.8, rise: 1.66, width: 0.964, ink: ink)
            context.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Mac Server Connect"
        return image
    }
}

#if GENERATE_APP_ICON
enum GenerateAppIcon {
    static func run() throws {
        guard CommandLine.arguments.count == 2 else { fatalError("Expected iconset directory") }
        let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let sizes = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
        for (points, scale) in sizes {
            let pixels = points * scale
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0),
                  let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("Cannot create icon bitmap") }
            let context = graphics.cgContext
            context.translateBy(x: 0, y: CGFloat(pixels))
            context.scaleBy(x: 1, y: -1)
            IconArtwork.drawAppIcon(in: context, size: CGFloat(pixels))
            guard let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("Cannot encode icon PNG") }
            let suffix = scale == 2 ? "@2x" : ""
            try data.write(to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
        }
    }
}
#endif
