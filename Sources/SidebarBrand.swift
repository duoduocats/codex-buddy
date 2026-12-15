import AppKit
import SwiftUI

struct SidebarBrand: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SidebarBrandDrawing(dark:colorScheme == .dark).frame(width:110,height:42)
            .accessibilityElement(children:.ignore).accessibilityLabel("CodexBuddy")
            .accessibilityIdentifier("buddy-sidebar-brand")
    }
}

struct SidebarBrandPlacement {
    let head: CGRect
    let wordmark: CGRect

    init(in bounds:CGRect) {
        let headSize = SidebarCatArtwork.bounds.size
        let scale = min(bounds.width/110,bounds.height/42)
        let headScale = min(44/headSize.width,38/headSize.height)*scale
        let headWidth = headSize.width*headScale,headHeight = headSize.height*headScale
        let artwork = SidebarWordmarkArtwork.bounds
        let typeScale = min(61/artwork.width,38/artwork.height)*scale
        let typeWidth = artwork.width*typeScale,typeHeight = artwork.height*typeScale
        let left = bounds.midX-(headWidth+5*scale+typeWidth)/2
        head = CGRect(x:left,y:bounds.midY-headHeight/2,width:headWidth,height:headHeight)
        wordmark = CGRect(x:head.maxX+5*scale,y:bounds.midY-typeHeight/2,width:typeWidth,height:typeHeight)
    }
}

private struct SidebarBrandDrawing: NSViewRepresentable {
    let dark: Bool
    func makeNSView(context:Context) -> SidebarBrandDrawingView { SidebarBrandDrawingView() }
    func updateNSView(_ view:SidebarBrandDrawingView,context:Context) {
        guard view.dark != dark else { return }
        view.dark = dark;view.needsDisplay = true
    }
}

private final class SidebarBrandDrawingView: NSView {
    var dark = false
    private var headTracking: NSTrackingArea?
    private var wiggle: Timer?
    private var progress = 0.0

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let headTracking { removeTrackingArea(headTracking) }
        let area = NSTrackingArea(rect: SidebarBrandPlacement(in:bounds).head,
                                  options:[.mouseEnteredAndExited, .activeInKeyWindow], owner:self)
        addTrackingArea(area)
        headTracking = area
    }

    override func mouseEntered(with event:NSEvent) {
        guard wiggle == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        // One short greeting. Re-entering mid-wiggle must not restart it.
        let start = CACurrentMediaTime()
        wiggle = Timer.scheduledTimer(withTimeInterval:1.0/60, repeats:true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let t = (CACurrentMediaTime() - start) / 0.84
                if t >= 1 || self.window == nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    timer.invalidate()
                    self.wiggle = nil
                    self.progress = 0
                } else {
                    self.progress = t
                }
                self.setNeedsDisplay(SidebarBrandPlacement(in:self.bounds).head.insetBy(dx:-2,dy:-2))
            }
        }
    }

    override func draw(_ dirtyRect:NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let placement = SidebarBrandPlacement(in:bounds)
        let neutral = (dark ? NSColor.white : NSColor.black).cgColor
        let blue = NSColor(srgbRed:22/255,green:133/255,blue:248/255,alpha:1).cgColor
        SidebarCatArtwork.draw(in:placement.head,context:context,ink:neutral,accent:blue,progress:progress)

        let artwork = SidebarWordmarkArtwork.bounds
        let scale = placement.wordmark.width/artwork.width
        context.saveGState()
        context.translateBy(x:placement.wordmark.minX,y:placement.wordmark.minY)
        context.scaleBy(x:scale,y:scale)
        context.translateBy(x:-artwork.minX,y:-artwork.minY)
        context.setFillColor(neutral)
        context.addPath(SidebarWordmarkArtwork.letters);context.fillPath()
        context.setFillColor(blue)
        for counter in SidebarWordmarkArtwork.counters { context.fillEllipse(in:counter) }
        context.restoreGState()
    }
}

// The sidebar mascot uses a symmetric head and prompt on a shared axis.
private enum SidebarCatArtwork {
    static let bounds = CGRect(x:93,y:46,width:333,height:282)
    static let body: CGPath = {
        let p = CGMutablePath()
        p.move(to:CGPoint(x:0,y:-84))
        p.addQuadCurve(to:CGPoint(x:-56,y:-76),control:CGPoint(x:-32,y:-84))
        // The original rounded ears have a horizontal tangent at the tip.
        p.addCurve(to:CGPoint(x:-108,y:-103),control1:CGPoint(x:-69,y:-89),control2:CGPoint(x:-92,y:-103))
        p.addCurve(to:CGPoint(x:-141,y:-56),control1:CGPoint(x:-131,y:-103),control2:CGPoint(x:-141,y:-81))
        p.addCurve(to:CGPoint(x:-131,y:-14),control1:CGPoint(x:-141,y:-40),control2:CGPoint(x:-136,y:-25))
        p.addCurve(to:CGPoint(x:-115,y:97),control1:CGPoint(x:-158,y:22),control2:CGPoint(x:-159,y:71))
        p.addCurve(to:CGPoint(x:0,y:123),control1:CGPoint(x:-85,y:116),control2:CGPoint(x:-40,y:123))
        p.addCurve(to:CGPoint(x:115,y:97),control1:CGPoint(x:40,y:123),control2:CGPoint(x:85,y:116))
        p.addCurve(to:CGPoint(x:131,y:-14),control1:CGPoint(x:159,y:71),control2:CGPoint(x:158,y:22))
        p.addCurve(to:CGPoint(x:141,y:-56),control1:CGPoint(x:136,y:-25),control2:CGPoint(x:141,y:-40))
        p.addCurve(to:CGPoint(x:108,y:-103),control1:CGPoint(x:141,y:-81),control2:CGPoint(x:131,y:-103))
        p.addCurve(to:CGPoint(x:56,y:-76),control1:CGPoint(x:92,y:-103),control2:CGPoint(x:69,y:-89))
        p.addQuadCurve(to:CGPoint(x:0,y:-84),control:CGPoint(x:32,y:-84))
        p.closeSubpath()
        p.move(to:CGPoint(x:-71,y:-9))
        p.addCurve(to:CGPoint(x:-55,y:-25),control1:CGPoint(x:-81,y:-19),control2:CGPoint(x:-65,y:-35))
        p.addLine(to:CGPoint(x:-16,y:13))
        p.addCurve(to:CGPoint(x:-16,y:29),control1:CGPoint(x:-11,y:17),control2:CGPoint(x:-11,y:25))
        p.addLine(to:CGPoint(x:-55,y:67))
        p.addCurve(to:CGPoint(x:-71,y:51),control1:CGPoint(x:-65,y:77),control2:CGPoint(x:-81,y:61))
        p.addLine(to:CGPoint(x:-41,y:21))
        p.closeSubpath()
        p.move(to:CGPoint(x:9,y:59))
        p.addCurve(to:CGPoint(x:9,y:38),control1:CGPoint(x:-5,y:59),control2:CGPoint(x:-5,y:38))
        p.addLine(to:CGPoint(x:67,y:38))
        p.addCurve(to:CGPoint(x:67,y:59),control1:CGPoint(x:81,y:38),control2:CGPoint(x:81,y:59))
        p.closeSubpath()
        // Rotate the complete mark as one shape so the prompt stays aligned with the ears.
        var pose = CGAffineTransform(translationX:241,y:199).rotated(by:-8 * .pi / 180)
        return p.copy(using:&pose)!
    }()

    static func draw(in rect:CGRect,context:CGContext,ink:CGColor,accent:CGColor,progress:Double) {
        context.saveGState()
        defer { context.restoreGState() }
        let scale = rect.width / bounds.width
        context.translateBy(x:rect.minX,y:rect.maxY)
        context.scaleBy(x:scale,y:-scale)
        context.translateBy(x:-bounds.minX,y:-bounds.minY)
        // Pivot the ears and face together. Only the two rays pulse.
        let phase = progress * 4 * .pi
        context.saveGState()
        context.translateBy(x:241,y:199)
        context.rotate(by:sin(phase) * (1-progress) * 8 * .pi/180)
        context.translateBy(x:-241,y:-199)
        context.setFillColor(ink)
        context.addPath(body)
        context.fillPath(using:.evenOdd)
        context.restoreGState()
        context.setAlpha((1 + cos(phase)) / 2)
        context.setStrokeColor(accent)
        context.setLineCap(.round)
        context.setLineWidth(17)
        context.strokeLineSegments(between:[CGPoint(x:384,y:80),CGPoint(x:400,y:55),
                                            CGPoint(x:394,y:111),CGPoint(x:418,y:100)])
    }
}
