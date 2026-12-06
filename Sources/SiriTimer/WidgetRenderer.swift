import AppKit

/// Draws the timer for a given layout. Expects a y-down context already scaled
/// so that one unit is one layout unit; `scale` is that factor, used for shadows
/// (which Core Graphics doesn't scale with the transform).
struct WidgetRenderer {
    let layout: WidgetLayout
    private let digitsFont: NSFont
    private let labelFont: NSFont

    init(layout: WidgetLayout) {
        self.layout = layout
        digitsFont = Design.digitsFont(size: layout.digitsFontSize)
        labelFont = Design.labelFont(size: layout.labelFontSize)
    }

    func draw(in ctx: CGContext, value: TimeInterval, scale s: CGFloat, digitsAlpha: CGFloat = 1) {
        if let shadow = layout.bodyShadow {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -shadow.down * s), blur: shadow.blur * s,
                          color: NSColor(white: 0, alpha: shadow.alpha).cgColor)
            ctx.addPath(roundedRect(layout.outerRect, layout.outerRadius))
            ctx.setFillColor(Design.outerBottom.cgColor)
            ctx.fillPath()
            ctx.restoreGState()
        }
        drawBezel(ctx)
        drawRuler(ctx, value: value)
        drawGlare(ctx)
        drawDigits(ctx, value: value, scale: s, alpha: digitsAlpha)
        drawPointer(ctx, scale: s)
    }

    // MARK: - Parts

    private func drawBezel(_ ctx: CGContext) {
        let outer = layout.outerRect
        fillVertical(ctx, path: roundedRect(outer, layout.outerRadius),
                     top: Design.outerTop, bottom: Design.outerBottom, from: outer.minY, to: outer.maxY)

        let face = layout.faceRect
        fillVertical(ctx, path: roundedRect(face, layout.faceRadius),
                     top: Design.faceTop, bottom: Design.faceBottom, from: face.minY, to: face.maxY)

        let w = layout.innerStrokeWidth
        ctx.addPath(roundedRect(layout.innerRect.insetBy(dx: w / 2, dy: w / 2), layout.innerRadius - w / 2))
        ctx.setStrokeColor(Design.innerStroke.cgColor)
        ctx.setLineWidth(w)
        ctx.strokePath()
    }

    private func drawRuler(_ ctx: CGContext, value: TimeInterval) {
        let w = layout.innerStrokeWidth
        let inner = layout.innerRect
        ctx.saveGState()
        ctx.addPath(roundedRect(inner.insetBy(dx: w, dy: w), layout.innerRadius - w))
        ctx.clip()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)

        let pps = Double(layout.pointsPerSecond)
        let px = Double(layout.pointerX)
        let margin = Double(layout.labelFontSize) // so labels just outside the view still draw
        let vMax = value + (px - Double(inner.minX) + margin) / pps
        let vMin = value - (Double(inner.maxX) - px + margin) / pps
        let first = Int((max(0, vMin) / Design.tickInterval).rounded(.up))
        let last = Int((min(TimerModel.maxDuration, vMax) / Design.tickInterval).rounded(.down))

        ctx.setFillColor(Design.tickColor.cgColor)
        if first <= last {
            for i in first...last {
                let v = Double(i) * Design.tickInterval
                let x = CGFloat(px + (value - v) * pps)
                let isLong = v.truncatingRemainder(dividingBy: Design.labelInterval) == 0
                let length = isLong ? layout.longTickLength : layout.shortTickLength
                ctx.fill(CGRect(x: x - layout.tickWidth / 2, y: layout.tickTop, width: layout.tickWidth, height: length))
                if isLong {
                    drawText(ctx, "\(Int(v / 60))", font: labelFont, color: .white, centerX: x, baseline: layout.labelBaseline)
                }
            }
        }

        // Fade both ends of the ruler.
        let stops = layout.rulerFade
        let colors = stops.map { NSColor(white: 0, alpha: $0.alpha).cgColor } as CFArray
        let locations = stops.map { $0.x / layout.size.width }
        let fade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: locations)!
        ctx.setBlendMode(.destinationIn)
        ctx.drawLinearGradient(fade, start: .zero, end: CGPoint(x: layout.size.width, y: 0), options: [])

        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    private func drawGlare(_ ctx: CGContext) {
        let triangle = CGMutablePath()
        triangle.addLines(between: layout.glareTriangle)
        triangle.closeSubpath()
        ctx.saveGState()
        ctx.addPath(roundedRect(layout.innerRect, layout.innerRadius))
        ctx.clip()
        fillVertical(ctx, path: triangle, top: NSColor(white: 1, alpha: 0.3), bottom: NSColor(white: 1, alpha: 0),
                     from: layout.glareTop, to: layout.glareBottom)
        ctx.restoreGState()
    }

    private func drawDigits(_ ctx: CGContext, value: TimeInterval, scale s: CGFloat, alpha: CGFloat) {
        let total = Int(max(0, value - 0.001).rounded(.up))
        let text = String(format: "%02d:%02d", total / 60, total % 60)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.setShadow(offset: CGSize(width: 0, height: layout.digitsShadowUp * s), blur: layout.digitsShadowBlur * s,
                      color: NSColor(white: 0, alpha: Design.shadowAlpha).cgColor)
        drawText(ctx, text, font: digitsFont, color: .white, centerX: layout.digitsCenterX, baseline: layout.digitsBaseline)
        ctx.restoreGState()
    }

    private func drawPointer(_ ctx: CGContext, scale s: CGFloat) {
        let w = Design.pointerSize.width, h = Design.pointerSize.height, tip = Design.pointerTipHeight
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: w / 2, y: 0), CGPoint(x: w, y: tip), CGPoint(x: w, y: h),
                                CGPoint(x: 0, y: h), CGPoint(x: 0, y: tip)])
        path.closeSubpath()

        ctx.saveGState()
        ctx.translateBy(x: layout.pointerOrigin.x, y: layout.pointerOrigin.y)
        ctx.scaleBy(x: layout.pointerScale, y: layout.pointerScale)

        ctx.setShadow(offset: CGSize(width: 0, height: layout.pointerShadowUp * s), blur: layout.pointerShadowBlur * s,
                      color: NSColor(white: 0, alpha: Design.shadowAlpha).cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        fillVertical(ctx, path: path, top: Design.pointerTop, bottom: Design.pointerBottom, from: 0, to: h)
        ctx.endTransparencyLayer()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)

        let glare = CGMutablePath()
        glare.addLines(between: Design.pointerGlareTriangle)
        glare.closeSubpath()
        ctx.addPath(path)
        ctx.clip()
        fillVertical(ctx, path: glare, top: NSColor(white: 1, alpha: 0.3), bottom: NSColor(white: 1, alpha: 0), from: 0, to: h)
        ctx.restoreGState()
    }

    // MARK: - Helpers

    private func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func fillVertical(_ ctx: CGContext, path: CGPath, top: NSColor, bottom: NSColor, from y0: CGFloat, to y1: CGFloat) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    private func drawText(_ ctx: CGContext, _ string: String, font: NSFont, color: NSColor, centerX: CGFloat, baseline: CGFloat) {
        let attributed = NSAttributedString(string: string, attributes: [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1) // y-down context
        ctx.textPosition = CGPoint(x: centerX - width / 2, y: baseline)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // MARK: - Offscreen

    /// Renders to a PNG of `pixels` width (height follows the layout).
    func png(value: TimeInterval, pixels width: Int) -> Data? {
        let height = Int((CGFloat(width) * layout.aspectRatio).rounded())
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let s = CGFloat(width) / layout.size.width
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let ctx = context.cgContext
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: s, y: -s)
        draw(in: ctx, value: value, scale: s)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
