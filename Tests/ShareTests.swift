#if canImport(BuddyTestCore)
@testable import BuddyTestCore
#endif
import AppKit
import ImageIO
import QuartzCore

@main struct ShareTests {
    static func check(_ condition:Bool,_ message:String) {
        guard condition else { fputs(message+"\n",stderr);exit(1) }
    }
    // Feedback tasks start on the next main actor turn. Allow for scheduling
    // delays on busy runners while checking the actual end state.
    @MainActor static func waitForFeedback(_ message:String, until restored:() -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by:.seconds(4))
        while !restored() && clock.now < deadline {
            try await Task.sleep(for:.milliseconds(20))
        }
        check(restored(),message)
    }
    static func checkTooltipPlacement() {
        let chart = CGRect(x:0,y:0,width:340,height:112)
        let narrowPlot = CGRect(x:0,y:0,width:118,height:112)
        let shiftedChart = CGRect(x:40,y:20,width:340,height:112)
        let cases:[(String,CGSize,CGPoint,CGRect,CGRect)] = [
            ("left endpoint",CGSize(width:132,height:44),CGPoint(x:0,y:24),chart,CGRect(x:4,y:24,width:132,height:44)),
            ("near left edge",CGSize(width:132,height:44),CGPoint(x:12,y:24),chart,CGRect(x:4,y:24,width:132,height:44)),
            ("middle",CGSize(width:132,height:44),CGPoint(x:170,y:24),chart,CGRect(x:104,y:24,width:132,height:44)),
            ("near right edge",CGSize(width:132,height:44),CGPoint(x:328,y:24),chart,CGRect(x:204,y:24,width:132,height:44)),
            ("right endpoint",CGSize(width:132,height:44),CGPoint(x:340,y:24),chart,CGRect(x:204,y:24,width:132,height:44)),
            ("top edge",CGSize(width:132,height:44),CGPoint(x:170,y:0),chart,CGRect(x:104,y:4,width:132,height:44)),
            ("bottom edge",CGSize(width:132,height:44),CGPoint(x:170,y:112),chart,CGRect(x:104,y:64,width:132,height:44)),
            ("large fitting content",CGSize(width:280,height:96),CGPoint(x:170,y:12),chart,CGRect(x:30,y:12,width:280,height:96)),
            ("large content near corner",CGSize(width:280,height:96),CGPoint(x:326,y:100),chart,CGRect(x:56,y:12,width:280,height:96)),
            ("oversize content",CGSize(width:500,height:150),CGPoint(x:170,y:24),chart,CGRect(x:4,y:4,width:332,height:104)),
            ("narrow plot center",CGSize(width:90,height:48),CGPoint(x:59,y:28),narrowPlot,CGRect(x:14,y:28,width:90,height:48)),
            ("narrow plot corner",CGSize(width:90,height:48),CGPoint(x:112,y:100),narrowPlot,CGRect(x:24,y:60,width:90,height:48)),
            ("narrow plot oversize width",CGSize(width:160,height:48),CGPoint(x:59,y:28),narrowPlot,CGRect(x:4,y:28,width:110,height:48)),
            ("shifted chart center",CGSize(width:132,height:44),CGPoint(x:210,y:42),shiftedChart,CGRect(x:144,y:42,width:132,height:44)),
            ("shifted chart top left",CGSize(width:132,height:44),CGPoint(x:43,y:16),shiftedChart,CGRect(x:44,y:24,width:132,height:44)),
            ("shifted chart bottom right",CGSize(width:132,height:44),CGPoint(x:379,y:131),shiftedChart,CGRect(x:244,y:84,width:132,height:44))
        ]
        for (label,size,anchor,bounds,expected) in cases {
            let frame = UsageTooltipPlacement.frame(contentSize:size,anchor:anchor,bounds:bounds)
            let inset = bounds.insetBy(dx:4,dy:4)
            check(frame.minX >= inset.minX && frame.maxX <= inset.maxX &&
                  frame.minY >= inset.minY && frame.maxY <= inset.maxY,
                  "\(label): the full tooltip frame must stay inside the chart padding")
            check(frame == expected,"\(label): tooltip must preserve centered placement when it fits and clamp at edges; got \(frame), expected \(expected)")
        }
        print("Native tooltip placement tests passed: chart endpoints, near edges, center, vertical bounds, large content, narrow plots, shifted bounds")
    }
    @MainActor static func main() async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        var calendar = Calendar(identifier:.gregorian);calendar.timeZone = .autoupdatingCurrent
        let now = calendar.date(from:DateComponents(year:2026,month:9,day:30,hour:12))!
        let statistics = UsageStatistics.demo(now:now)
        guard CommandLine.arguments.count > 1,
              let icon = NSImage(contentsOfFile:CommandLine.arguments[1]),
              let mascot = BuddyBrand.transparentMascot(from:icon) else { fatalError("Public app icon fixture is required") }
        guard CommandLine.arguments.count > 2,
              let canonical = NSImage(contentsOfFile:CommandLine.arguments[2]),
              let renderedCanonical = BuddyBrand.canonicalMark(from:canonical),
              let expectedCG = mascot.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let actualCG = renderedCanonical.cgImage(forProposedRect:nil,context:nil,hints:nil) else { fatalError("Canonical brand fixture is required") }
        check(expectedCG.width == actualCG.width && expectedCG.height == actualCG.height,"The independent mark must preserve canonical dimensions")
        let expectedPixels=NSBitmapImageRep(cgImage:expectedCG),actualPixels=NSBitmapImageRep(cgImage:actualCG)
        for y in 0..<expectedCG.height { for x in 0..<expectedCG.width {
            let expected=expectedPixels.colorAt(x:x,y:y)!.usingColorSpace(.deviceRGB)!
            let actual=actualPixels.colorAt(x:x,y:y)!.usingColorSpace(.deviceRGB)!
            check(abs(expected.alphaComponent-actual.alphaComponent) < 0.005,"The independent mark must preserve the original silhouette and cutouts")
            if expected.alphaComponent > 0.1 {
                check(abs(expected.redComponent-actual.redComponent) < 0.01 && abs(expected.greenComponent-actual.greenComponent) < 0.01 && abs(expected.blueComponent-actual.blueComponent) < 0.01,"The independent sharing mark colors must remain unchanged")
            }
        } }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("buddy-share-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:directory) }
        for days in [7,14,30] {
            for dark in [false,true] {
                guard let logo = BuddyBrand.logo(fromMascot:mascot,dark:dark),
                      let logoCG = logo.cgImage(forProposedRect:nil,context:nil,hints:nil),
                      let payload = UsageImageExporter.render(statistics:statistics,days:days,now:now,dark:dark,logo:logo),
                      let bitmap = NSBitmapImageRep(data:payload.png) else { fatalError("Native usage export must render a valid PNG") }
                fputs("Export \(days)d \(dark ? "dark" : "light"): \(bitmap.pixelsWide) × \(bitmap.pixelsHigh) pixels\n",stderr)
                check(bitmap.pixelsWide == 760 && bitmap.pixelsHigh >= 400 && bitmap.pixelsHigh < 700,
                             "Export must contain the graphic logo, chart and five metrics at 2x density")
                let ratio = Double(logoCG.width)/Double(logoCG.height)
                check((1.2...1.6).contains(ratio),"Logo must keep the app's head proportions without the row of four feet")
                let logoBitmap = NSBitmapImageRep(cgImage:logoCG)
                var transparent = 0
                for y in 0..<logoCG.height {
                    var rowHasInk = false
                    for x in 0..<logoCG.width {
                        let alpha = logoBitmap.colorAt(x:x,y:y)!.alphaComponent
                        if alpha > 0 { rowHasInk = true } else { transparent += 1 }
                    }
                    check(rowHasInk,"A head-only logo must not contain a detached row of feet below an empty gap")
                }
                check(transparent > 100,"Logo must retain its transparent background and terminal cutouts")
                var offset = 8
                while offset+12 <= payload.png.count {
                    let size = payload.png[offset..<offset+4].reduce(0) { ($0<<8)|Int($1) }
                    let type = String(data:payload.png[offset+4..<offset+8],encoding:.ascii)!
                    check(!["eXIf","tEXt","zTXt","iTXt"].contains(type),"Export must not include text or EXIF metadata")
                    offset += size+12
                }
                let filename = UsageImageExporter.filename(now:now,days:days)
                check(filename == "Codex-Buddy-usage-2026-09-30-\(days)d.png","Export filename must use the selected date range")
                let preview = payload.activityItem(filename:filename)
                check(preview.imageProvider != nil,"The native share sheet must receive an explicit image thumbnail")
                check((preview.item as? NSItemProvider)?.suggestedName == filename,
                      "The shared PNG must retain a safe suggested filename")
                let url = directory.appendingPathComponent(filename)
                try payload.save(to:url)
                let saved = try Data(contentsOf:url)
                check(saved == payload.png,"Saved PNG must equal the generated image")
                let board = NSPasteboard.withUniqueName()
                check(payload.copy(to:board),"Image must copy to an isolated test pasteboard")
                check(board.data(forType:.png) == payload.png && board.canReadObject(forClasses:[NSImage.self],options:nil),
                             "Copy must support both PNG bytes and native image pasting")
                board.releaseGlobally()
            }
        }
        let weekly = LimitWindow(usedPercent:41,windowDurationMins:10_080,resetsAt:now.addingTimeInterval(86_400).timeIntervalSince1970)
        let summary = UsageQuotaSummary(window:weekly,credits:3,now:now)
        let short = LimitWindow(usedPercent:22,windowDurationMins:300,resetsAt:now.addingTimeInterval(3600).timeIntervalSince1970)
        let shortSummary = UsageQuotaSummary(window:short,credits:3,now:now)
        let missing = UsageShareButton.Content.quota(.init(window:nil,credits:nil,now:now),title:"Loading")
        check(!missing.available && missing.render(now:now,dark:false) == nil,"Do not share a missing quota")
        let contents: [UsageShareButton.Content] = [
            .daily(statistics:statistics,days:14),
            .quota(summary,title:weekly.label), .quota(shortSummary,title:short.label)
        ]
        check(contents[1].title == weekly.label && contents[2].title == short.label,"Use the selected quota label")
        check(contents[2].filename(now:now) == "Codex-Buddy-quota-2026-09-30.png",
              "A five-hour quota must never be saved as a weekly limit")
        let recovered = UsageShareControl(frame:.zero)
        recovered.configure(quickCopy:true,enabled:true)
        recovered.image = nil
        recovered.configure(quickCopy:true,enabled:true)
        check(recovered.image != nil,"Reinstall a missing button image even if the symbol name is unchanged")
        recovered.setHovered(true)
        recovered.configure(quickCopy:true,enabled:false)
        check(recovered.image != nil && recovered.symbolName == "square.and.arrow.up","Disabled sharing keeps its rest icon")
        recovered.configure(quickCopy:true,enabled:true)
        check(recovered.symbolName == "square.and.arrow.up","Enabling data must not restore old hover state")
        for content in contents {
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            var copies = 0
            var openedPanel = false
            let share = UsageShareButton(content:content,now:now,dark:false,quickCopy:true,
                presentationChanged:{ if $0 { openedPanel = true } },
                copyImage:{ image in copies += 1;return image.copy(to:board) })
            let coordinator = share.makeCoordinator()
            let button = UsageShareControl(frame:.zero)
            button.configure(quickCopy:true,enabled:true)
            check(button.symbolName == "square.and.arrow.up","Quick share uses the share icon at rest")
            button.setHovered(true)
            check(button.symbolName == "doc.on.doc" && button.image != nil,"Quick share shows a copy icon on hover")
            button.setHovered(false)
            check(button.symbolName == "square.and.arrow.up","Leaving before copying immediately restores the share icon")
            button.setHovered(true)
            coordinator.share(button)
            check(copies == 1 && !openedPanel && board.data(forType:.png).flatMap(NSBitmapImageRep.init(data:))?.pixelsWide == 760,
                  "Quick sharing must copy exactly one rendered image without opening a share menu")
            check(button.symbolName == "checkmark","The checkmark requires a successful copy")
            try await waitForFeedback("After the checkmark, a hovered button still shows copy") {
                button.symbolName == "doc.on.doc"
            }
            button.showCopied()
            button.setHovered(false)
            check(button.symbolName == "square.and.arrow.up","Leaving during copy feedback immediately restores the share icon")
            button.setHovered(true)
            check(button.symbolName == "doc.on.doc","Returning before the original feedback deadline shows copy, not the old checkmark")
            button.configure(quickCopy:false,enabled:true)
            button.setHovered(true)
            check(button.symbolName == "square.and.arrow.up","Normal sharing keeps its icon on hover")
        }
        check(UsageImageExporter.quotaFilename(now:now,weekly:true) == "Codex-Buddy-weekly-limit-2026-09-30.png",
              "Weekly exports must use a distinct filename")
        for dark in [false,true] {
            guard let image = UsageImageExporter.renderQuota(summary,title:weekly.label,dark:dark),
                  let bitmap = NSBitmapImageRep(data:image.png) else { fatalError("Weekly summary must render in both appearances") }
            check(bitmap.pixelsWide == 760 && bitmap.pixelsHigh >= 440,
                  "Weekly images must include the same 160-point quota dial and summary as the panel")
            // An unsupported AppKit view renders as a yellow placeholder in ImageRenderer.
            // Check the dial region separately from the blue percentage on the right.
            var dialInk = 0, placeholder = 0
            for y in stride(from:110,to:420,by:4) {
                for x in stride(from:40,to:348,by:4) {
                    guard let pixel = bitmap.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if pixel.blueComponent - pixel.redComponent > 0.4 { dialInk += 1 }
                    if pixel.redComponent > 0.92 && pixel.greenComponent > 0.65 && pixel.blueComponent < 0.15 {
                        placeholder += 1
                    }
                }
            }
            check(dialInk > 90 && placeholder == 0,"Weekly sharing must render the blue dial without missing-view placeholders")
        }
        let previewButtons = [UsageShareControl(frame:.zero),UsageShareControl(frame:.zero)]
        for button in previewButtons {
            button.configure(quickCopy:false,enabled:true,tracksHover:false)
            button.configure(quickCopy:true,enabled:true,tracksHover:false)
            check(button.symbolName == "doc.on.doc" && button.contentTintColor == .controlAccentColor,
                  "Enabling quick sharing must briefly highlight each preview button")
            button.setHovered(true)
        }
        try await waitForFeedback("Both icons return to share even if the pointer is over the read-only preview") {
            previewButtons.allSatisfy { $0.symbolName == "square.and.arrow.up" && $0.contentTintColor == nil }
        }
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:80,height:60),styleMask:.borderless,backing:.buffered,defer:false)
        let animatedButton = UsageShareControl(frame:NSRect(x:16,y:16,width:20,height:20))
        animatedButton.wantsLayer = true
        window.contentView?.addSubview(animatedButton)
        animatedButton.configure(quickCopy:true,enabled:true)
        animatedButton.setHovered(true)
        let transition = animatedButton.layer?.animation(forKey:UsageShareMotion.symbolFadeKey) as? CATransition
        check(transition?.type == .fade && transition?.duration == UsageShareMotion.fadeDuration,
              "Changing a share icon in a window must start the native fade")
        animatedButton.configure(quickCopy:true,enabled:true,reduceMotion:true)
        animatedButton.setHovered(false)
        check(animatedButton.symbolName == "square.and.arrow.up" &&
              animatedButton.layer?.animation(forKey:UsageShareMotion.symbolFadeKey) == nil,
              "Reduce Motion bypasses the fade and leaves the correct icon")
        print("Native sharing tests passed: image export, isolated clipboard, hover and successful-copy feedback")
        checkTooltipPlacement()
    }
}
