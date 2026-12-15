import AppKit
import SwiftUI

enum DuoDrawing {
    static func silhouette() -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 582, y: 252))
        p.curve(to: .init(x: 325,y: 322), controlPoint1: .init(x: 495,y: 172), controlPoint2: .init(x: 351,y: 202))
        p.curve(to: .init(x: 253,y: 582), controlPoint1: .init(x: 205,y: 348), controlPoint2: .init(x: 165,y: 488))
        p.curve(to: .init(x: 443,y: 773), controlPoint1: .init(x: 220,y: 712), controlPoint2: .init(x: 328,y: 794))
        p.curve(to: .init(x: 700,y: 730), controlPoint1: .init(x: 528,y: 862), controlPoint2: .init(x: 670,y: 804))
        p.curve(to: .init(x: 770,y: 443), controlPoint1: .init(x: 821,y: 705), controlPoint2: .init(x: 858,y: 541))
        p.curve(to: .init(x: 582,y: 252), controlPoint1: .init(x: 810,y: 321), controlPoint2: .init(x: 707,y: 226))
        p.close(); return p
    }
    static func image(size: NSSize, window: LimitWindow?, credits: Int?, now: Date, menu: Bool, stale: Bool = false, dark: Bool = false, menuShowsPercentage: Bool = false, menuTheme: MenuBarTheme = .ring, showsLabel: Bool = true) -> NSImage {
        let result = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            let cat = menu && menuTheme == .duoDuoCat
            let layout = MenuIconLayout.inRect(rect,theme:menuTheme)
            // The full-size dial includes the cat above the arc and the four
            // credit dots below. Keep its silhouette independent of the balance.
            let s = menu ? layout.scale : min(rect.width / 256, rect.height / 290)
            ctx.translateBy(x: menu ? layout.origin.x : rect.midX-11*s, y: menu ? layout.origin.y : rect.midY+24*s)
            ctx.scaleBy(x: s, y: s)
            let ink = dark ? NSColor.white : NSColor.black
            let accent = menu ? ink : BuddyBrand.quotaInk(dark:dark)
            // Keep both colors on one silhouette; avoid independent pixel rounding.
            let strokeWidth: CGFloat = cat ? DuoDuoCatGeometry.strokeWidth : menu ? 17 : 15
            let fraction = max(0,min(1,(window?.remaining ?? 0) / 100))
            // The status item must remain legible on a variable menu-bar backdrop.
            let gray = menu
                ? NSColor(white:dark ? 145.0/255 : 140.0/255,alpha:1)
                : accent.withAlphaComponent(dark ? 0.25 : 0.16)
            // Clip a single rounded silhouette, then divide its colors with a radial
            // straight edge. A tiny remainder must never become a full circular cap.
            let ring: CGPath
            if cat { ring = DuoDuoCatGeometry.silhouette }
            else if menu { ring = MenuIconLayout.ringSilhouette }
            else {
                let outline = CGMutablePath()
                outline.addArc(center:.zero,radius:100,startAngle:150 * .pi / 180,endAngle:390 * .pi / 180,clockwise:false)
                ring = outline.copy(strokingWithWidth:strokeWidth,lineCap:.round,lineJoin:.round,miterLimit:10)
            }
            ctx.saveGState()
            ctx.addPath(ring);ctx.clip()
            gray.setFill();NSRect(x:-120,y:-120,width:240,height:240).fill()
            accent.setFill()
            if fraction >= 1 {
                NSRect(x:-120,y:-120,width:240,height:240).fill()
            } else if fraction > 0 {
                let sector = CGMutablePath()
                sector.move(to:.zero)
                let start: CGFloat = cat ? DuoDuoCatGeometry.leftAngle : 150 * .pi / 180
                let sweep: CGFloat = cat ? 2 * .pi + DuoDuoCatGeometry.capAngle - start : 240 * .pi / 180
                sector.addArc(center:.zero,radius:200,startAngle:start - 10 * .pi / 180,endAngle:start + sweep * CGFloat(fraction),clockwise:false)
                sector.closeSubpath()
                ctx.addPath(sector);ctx.fillPath()
            }
            ctx.restoreGState()
            accent.setFill()
            let dots = cat ? DuoDuoCatGeometry.resetDots : MenuIconLayout.ringDots
            for (index, point) in dots.enumerated() {
                // Preserve subpixel centers and common radii in the 2x raster.
                let radius: CGFloat = cat ? DuoDuoCatGeometry.dotDiameter / 2 : menu ? 12 : 10.5
                let dot = NSBezierPath(ovalIn:NSRect(x:point.x-radius,y:point.y-radius,width:radius*2,height:radius*2))
                if let credits, index < credits { dot.fill() }
                else { gray.setFill();dot.fill();accent.setFill() }
            }
            let title = menu && menuShowsPercentage
                ? window.map { String(format:"%.0f%%",$0.remaining) } ?? "—"
                : (menu ? window?.countdown(now:now) : window?.detailCountdown(now:now)) ?? "—"
            let text = label(title, ink:ink, menu:menu)
            let textSize = text.size()
            if menu && showsLabel {
                // Leave roughly 2 pt inside the 21 pt menu glyph. Fit wide
                // labels horizontally so their cap height stays readable.
                ctx.saveGState()
                ctx.scaleBy(x:min(1,128 / textSize.width),y:1)
                text.draw(at:.init(x:-textSize.width/2,y:-textSize.height/2+(cat ? -7 : 2)))
                ctx.restoreGState()
            }
            if !menu {
                // Rasterize the entire dial together so the share renderer gets
                // the same countdown, paws and remaining credits as the panel.
                text.draw(at:.init(x:-textSize.width/2,y:-textSize.height/2))
                drawCompanion(in:ctx,dark:dark)
            }
            if stale {
                let p = NSBezierPath(ovalIn:NSRect(x:108,y:-3,width:10,height:10));ink.setFill();p.fill()
            }
            ctx.restoreGState(); return true
        }
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*2),pixelsHigh:Int(size.height*2),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        result.draw(in:NSRect(origin:.zero,size:size))
        NSGraphicsContext.restoreGraphicsState()
        let cached = NSImage(size:size);cached.addRepresentation(bitmap);cached.isTemplate=false
        return cached
    }

    // Lay out digits and units independently. At status-item scale the unit
    // can otherwise run into the last digit or touch the inside of the ring.
    private static func label(_ title: String, ink: NSColor, menu: Bool) -> NSAttributedString {
        let hasUnit = menu && title.count > 1
        let digits = hasUnit ? String(title.dropLast()) : title
        let percent = title.last == "%"
        let size: CGFloat = menu ? (percent ? 70 : 78) : 45
        func formatted(_ size: CGFloat) -> NSAttributedString {
            let font = menu && digits.count >= 3
                ? NSFont.systemFont(ofSize:size,weight:.semibold,width:.condensed)
                : NSFont.monospacedDigitSystemFont(ofSize:size,weight:.semibold)
            let result = NSMutableAttributedString(string:digits,attributes:[
                .font:font,.foregroundColor:ink,.kern:size * (menu ? 0.075 : 0.035)
            ])
            if hasUnit {
                let unit = NSFont.systemFont(ofSize:size * (percent ? 0.78 : 0.86),weight:.semibold)
                result.append(NSAttributedString(string:String(title.suffix(1)),attributes:[
                    .font:unit,.foregroundColor:ink,.baselineOffset:(font.capHeight-unit.capHeight)*0.45
                ]))
            }
            return result
        }
        let text = formatted(size)
        let limit: CGFloat = 148
        let width = text.size().width
        return width > limit ? formatted(size * limit / width) : text
    }

    private static func drawCompanion(in context: CGContext, dark: Bool) {
        context.saveGState()
        defer { context.restoreGState() }
        // Anchor the hanging paw to the fixed dial at one o'clock. The head
        // rests more horizontally than the arc so the curled tail stays clear.
        context.rotate(by:.pi / 6)
        context.translateBy(x:0,y:-100)
        context.interpolationQuality = .high
        context.setShadow(offset:CGSize(width:0,height:2),blur:5,color:NSColor.black.withAlphaComponent(0.18).cgColor)
        let image: NSImage
        let frame: NSRect
        if let cat = BuddyBrand.panelBuddy, cat.size.width > 0 {
            image = cat
            context.rotate(by:-4 * .pi / 180)
            let width: CGFloat = 115
            frame = NSRect(x:-60,y:-61.5,width:width,height:width * cat.size.height / cat.size.width)
        } else if let head = BuddyBrand.head(dark:dark) {
            image = head
            frame = NSRect(x:-30,y:-54,width:60,height:48)
        } else { return }
        image.draw(in:frame,from:.zero,operation:.sourceOver,
            fraction:1,respectFlipped:true,hints:nil)
    }
}

struct DuoIcon: View {
    let window: LimitWindow?
    let credits: Int?
    let now: Date
    var compact = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let width: CGFloat = compact ? 154 : 210
        let height: CGFloat = compact ? 160 : 218
        Image(nsImage:DuoDrawing.image(size:.init(width:width,height:height),window:window,credits:credits,now:now,menu:false,dark:scheme == .dark))
            .frame(width:width,height:height)
            .accessibilityLabel(L("下次重置 \(window?.detailCountdown(now:now) ?? "—")，剩余重置次数 \(credits.map(String.init) ?? "—")", "Resets in \(window?.detailCountdown(now:now) ?? "—"), \(credits.map(String.init) ?? "—") reset credits available"))
    }
}
