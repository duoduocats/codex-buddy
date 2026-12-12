import AppKit
import CoreText
import SwiftUI

/// The mascot rests on the visible outline of the final digit. Text-layout
/// advances include side bearings that vary considerably for 1, 7 and 0.
struct ForecastQuotaFigure: NSViewRepresentable {
    let digits: String
    let hasValue: Bool
    @Environment(\.colorScheme) private var scheme

    func makeNSView(context: Context) -> ForecastFigureView {
        let view = ForecastFigureView()
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: ForecastFigureView, context: Context) {
        view.configure(digits: digits, hasValue: hasValue, dark: scheme == .dark)
    }
}

final class ForecastFigureView: NSView {
    private static let mascot = Bundle.main.url(forResource: "ForecastBuddy", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }
    private static let font = NSFont.systemFont(ofSize: 200, weight: .black)
    private var digits = ""
    private var hasValue = false
    private var dark = false

    func configure(digits: String, hasValue: Bool, dark: Bool) {
        guard digits != self.digits || dark != self.dark || hasValue != self.hasValue else { return }
        self.digits = digits
        self.hasValue = hasValue
        self.dark = dark
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, !digits.isEmpty, !bounds.isEmpty else { return }
        let color = BuddyBrand.quotaInk(dark:dark)
        let numbers = digits.map { Run(String($0), color: color) }
        guard let last = numbers.last else { return }
        let percent = Run("%", color: color)
        let spacing: CGFloat = 0.022
        let ratio = numbers.reduce(CGFloat.zero) { $0 + $1.ratio } + spacing * CGFloat(numbers.count - 1)
        let signRatio: CGFloat = hasValue ? 0.82 : 0
        let totalRatio = ratio + (hasValue ? spacing + signRatio : 0)
        let height = min(bounds.height / 1.53, (bounds.width - 22) / totalRatio)
        guard height > 0 else { return }

        let lastWidth = last.ratio * height
        let anchor = (ratio - last.ratio * 0.5) * height
        let catWidth = min(height * 1.035, max(height * 0.79, lastWidth * 0.99))
        let catHeight = catWidth * 381 / 520
        // At one digit, leave the upper-left corner clear for the window selector.
        let margin = (bounds.width - height * totalRatio) / 2
        let leading = min(2 * margin, max(margin, bounds.width * 0.39 - anchor + catWidth * 0.30))
        let base = max(6, (bounds.height - height - catHeight * 0.6) / 2)
        let top = hasValue ? base + height : bounds.midY - height * 0.04
        let catFrame = CGRect(x: leading + anchor - catWidth * 0.30,
                              y: top - catHeight * 0.395, width: catWidth, height: catHeight)

        context.saveGState()
        defer { context.restoreGState() }
        if hasValue {
            let center = CGPoint(x: leading + height * totalRatio / 2, y: base + 1)
            let colors = [NSColor.black.withAlphaComponent(dark ? 0.32 : 0.14).cgColor,
                          NSColor.black.withAlphaComponent(0).cgColor]
            if let shadow = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil) {
                context.saveGState()
                context.translateBy(x: center.x, y: center.y)
                context.scaleBy(x: height * totalRatio * 0.52, y: min(base + 1, height * 0.048))
                context.drawRadialGradient(shadow, startCenter: .zero, startRadius: 0,
                                           endCenter: .zero, endRadius: 1, options: [])
                context.restoreGState()
            }
        }
        context.setShadow(offset: CGSize(width: 0, height: 2), blur: 5,
                          color: color.withAlphaComponent(dark ? 0.04 : 0.07).cgColor)
        var x = leading
        let digitHeight = hasValue ? height : height * 0.15
        for number in numbers {
            let frame = CGRect(x:x,y:top - digitHeight,width:number.ratio * height,height:digitHeight)
            number.draw(in:frame,context:context)
            x = frame.maxX + spacing * height
        }
        if hasValue {
            percent.draw(in: CGRect(x: x, y: base + height * 0.016,
                                    width: signRatio * height, height: height * 0.75), context: context)
        }
        // Core Graphics shadows follow the destination's device coordinates.
        let drop = min(7, height * 0.034)
        context.setShadow(offset: CGSize(width: 0, height: drop), blur: drop * 1.15,
                          color: NSColor.black.withAlphaComponent(0.22).cgColor)
        Self.mascot?.draw(in: catFrame, from: .zero, operation: .sourceOver, fraction: 1)
    }

    @MainActor private struct Run {
        let line: CTLine
        let bounds: CGRect
        let ratio: CGFloat

        init(_ text: String, color: NSColor) {
            let font = text == "0" ? NSFont.systemFont(ofSize: 200, weight: .black, width: .expanded)
                                   : ForecastFigureView.font
            let value = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
            line = CTLineCreateWithAttributedString(value)
            bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            if text == "—" { ratio = 1.18 }
            else if text == "0" { ratio = 1.055 }
            else { ratio = min(0.99, 1.025 * bounds.width / max(1, bounds.height)) }
        }

        func draw(in frame: CGRect, context: CGContext) {
            guard !bounds.isEmpty else { return }
            context.saveGState()
            context.translateBy(x: frame.minX, y: frame.minY)
            context.scaleBy(x: frame.width / bounds.width, y: frame.height / bounds.height)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -bounds.minX, y: -bounds.minY)
            CTLineDraw(line, context)
            context.restoreGState()
        }
    }
}
