import AppKit

/// Geometry for one rendering of the timer: the widget itself, or the app icon.
/// Coordinates have y pointing down.
struct WidgetLayout {
    var size: CGSize
    var outerRect: CGRect
    var outerRadius: CGFloat
    var faceRect: CGRect
    var faceRadius: CGFloat
    var innerRect: CGRect          // Thin Silver Rim, 3 px border drawn inside
    var innerRadius: CGFloat
    var innerStrokeWidth: CGFloat

    var pointerX: CGFloat          // where the current value sits on the ruler
    var pointsPerSecond: CGFloat
    var tickTop: CGFloat
    var shortTickLength: CGFloat
    var longTickLength: CGFloat
    var tickWidth: CGFloat
    var labelBaseline: CGFloat
    var labelFontSize: CGFloat
    /// Horizontal alpha mask for the ruler (x, alpha).
    var rulerFade: [(x: CGFloat, alpha: CGFloat)]

    var glareTriangle: [CGPoint]   // intersected with innerRect
    var glareTop: CGFloat
    var glareBottom: CGFloat

    var digitsCenterX: CGFloat
    var digitsBaseline: CGFloat
    var digitsFontSize: CGFloat
    var digitsShadowUp: CGFloat
    var digitsShadowBlur: CGFloat

    var pointerOrigin: CGPoint
    var pointerScale: CGFloat      // relative to the 22 × 90 Sketch pointer
    var pointerShadowUp: CGFloat
    var pointerShadowBlur: CGFloat

    /// Drop shadow under the whole body (icon only): (offset down, blur, alpha).
    var bodyShadow: (down: CGFloat, blur: CGFloat, alpha: CGFloat)?

    var aspectRatio: CGFloat { size.height / size.width }
}

extension WidgetLayout {
    /// The widget, measured from "Siri Timer.sketch". Origin is the top-left of
    /// the "Thick Silver Rim" layer.
    static let widget = WidgetLayout(
        size: CGSize(width: 1921, height: 585),
        outerRect: CGRect(x: 0, y: 0, width: 1921, height: 585),
        outerRadius: 64,
        faceRect: CGRect(x: 15, y: 15, width: 1890, height: 555),
        faceRadius: 54,
        innerRect: CGRect(x: 23, y: 22, width: 1875, height: 541),
        innerRadius: 50,
        innerStrokeWidth: 3,
        pointerX: 962,
        pointsPerSecond: 6.4, // 384 px per minute
        tickTop: 481,
        shortTickLength: 35,
        longTickLength: 51,
        tickWidth: 3,
        labelBaseline: 476,
        labelFontSize: 76,
        rulerFade: [(13, 0), (160, 1), (1761, 1), (1908, 0)],
        glareTriangle: [CGPoint(x: 1846.5, y: 22.5), CGPoint(x: 19.6, y: 579.8), CGPoint(x: 23.5, y: 22.5)],
        glareTop: 22.5,
        glareBottom: 563,
        digitsCenterX: 964.5,
        digitsBaseline: 333,
        digitsFontSize: 303,
        digitsShadowUp: 6,
        digitsShadowBlur: 2,
        pointerOrigin: CGPoint(x: 951, y: 480),
        pointerScale: 1,
        pointerShadowUp: 2,
        pointerShadowBlur: 5,
        bodyShadow: nil
    )

    /// The app icon: the same parts on a 1024 canvas, in the standard 824 px macOS icon body.
    static let icon: WidgetLayout = {
        let k: CGFloat = 1.6 // detail scale relative to the widget
        let outer = CGRect(x: 100, y: 100, width: 824, height: 824)
        let face = outer.insetBy(dx: 15 * k, dy: 15 * k)
        let inner = outer.insetBy(dx: 23 * k, dy: 23 * k)
        let pointerHeight = 90 * k
        let tickTop = face.maxY - pointerHeight + 1
        let fadeRamp: CGFloat = 110
        return WidgetLayout(
            size: CGSize(width: 1024, height: 1024),
            outerRect: outer,
            outerRadius: 185,
            faceRect: face,
            faceRadius: 185 - 15 * k,
            innerRect: inner,
            innerRadius: 185 - 23 * k,
            innerStrokeWidth: 3 * k,
            pointerX: 512,
            pointsPerSecond: 7.3,
            tickTop: tickTop,
            shortTickLength: 35 * k,
            longTickLength: 51 * k,
            tickWidth: 3 * k,
            labelBaseline: tickTop - 5 * k,
            labelFontSize: 76 * k,
            rulerFade: [(inner.minX, 0), (inner.minX + fadeRamp, 1), (inner.maxX - fadeRamp, 1), (inner.maxX, 0)],
            glareTriangle: [CGPoint(x: inner.maxX - 40, y: inner.minY), CGPoint(x: inner.minX - 4, y: inner.maxY + 17),
                            CGPoint(x: inner.minX, y: inner.minY)],
            glareTop: inner.minY,
            glareBottom: inner.maxY,
            digitsCenterX: 512,
            digitsBaseline: 485,
            digitsFontSize: 240,
            digitsShadowUp: 6,
            digitsShadowBlur: 2,
            pointerOrigin: CGPoint(x: 512 - 11 * k, y: face.maxY - pointerHeight),
            pointerScale: k,
            pointerShadowUp: 2 * k,
            pointerShadowBlur: 5 * k,
            bodyShadow: (down: 10, blur: 24, alpha: 0.35)
        )
    }()
}

/// Colors and fixed shapes shared by every layout.
enum Design {
    static let tickInterval: Double = 5
    static let labelInterval: Double = 60

    static let outerTop = NSColor(white: 205 / 255, alpha: 1)
    static let outerBottom = NSColor(white: 218 / 255, alpha: 1)
    static let faceTop = NSColor(white: 0, alpha: 1)
    static let faceBottom = NSColor(white: 33 / 255, alpha: 1)
    static let innerStroke = NSColor(white: 130 / 255, alpha: 1)
    static let tickColor = NSColor(white: 139 / 255, alpha: 1)
    static let shadowAlpha: CGFloat = 0.5

    // Pointer, in Sketch units: 22 × 90 with a 12 px tall tip.
    static let pointerSize = CGSize(width: 22, height: 90)
    static let pointerTipHeight: CGFloat = 12
    static let pointerTop = NSColor(srgbRed: 207 / 255, green: 26 / 255, blue: 43 / 255, alpha: 1)
    static let pointerBottom = NSColor(srgbRed: 137 / 255, green: 7 / 255, blue: 15 / 255, alpha: 1)
    static let pointerGlareTriangle = [CGPoint(x: 0, y: 89.6), CGPoint(x: 29, y: -13.4), CGPoint(x: 0, y: -13.4)]

    static func digitsFont(size: CGFloat) -> NSFont {
        monospacedDigits(NSFont(name: "HelveticaNeue-Light", size: size) ?? .systemFont(ofSize: size, weight: .light))
    }

    static func labelFont(size: CGFloat) -> NSFont {
        NSFont(name: "HelveticaNeue-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium)
    }

    private static func monospacedDigits(_ font: NSFont) -> NSFont {
        let descriptor = font.fontDescriptor.addingAttributes([
            .featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]]
        ])
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
    }
}
