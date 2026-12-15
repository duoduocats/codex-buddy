#if canImport(BuddyTestCore)
@testable import BuddyTestCore
#endif
import AppKit
import SwiftUI

private final class PanelPreferences: UserDefaults {
    var values: [String:Any] = [:]
    override func object(forKey key:String) -> Any? { values[key] }
    override func bool(forKey key:String) -> Bool { values[key] as? Bool ?? false }
    override func data(forKey key:String) -> Data? { values[key] as? Data }
    override func set(_ value:Any?,forKey key:String) { values[key] = value }
    override func removeObject(forKey key:String) { values.removeValue(forKey:key) }
}

@main struct PanelLayoutTests {
    @MainActor static func main() async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let preferences = PanelPreferences()
        let model = AppModel(preferences:preferences,
            client:UsageClient(credentialProvider:{ fatalError("UI fixtures never read credentials") }))
        model.useDemo()
        // Exercise message removal with a relative fixture, independent of the
        // fixed challenge calendar, which may already have ended on the host.
        guard let message=model.reminders.upcoming else { fatalError("Missing synthetic reset message") }
        model.reminders.useDemo(now:model.now,messages:[message])
        precondition(!model.reminders.panelAnnouncements(at:model.now).isEmpty,"The message-removal fixture must start with a visible message")
        let panel = QuotaPanel(maximumHeight:580)
        let hosting = NSHostingController(rootView:UsageView(model:model,settings:{},
            contentHeightChanged:{ panel.setContentHeight($0) }))
        hosting.sizingOptions = []
        panel.contentViewController = hosting
        let anchor = NSWindow(contentRect:NSRect(x:100,y:NSScreen.main!.visibleFrame.maxY+1,width:34,height:24),
            styleMask:[.borderless],backing:.buffered,defer:false)
        anchor.isReleasedWhenClosed = false
        let button = NSButton(frame:NSRect(x:0,y:0,width:34,height:24))
        anchor.contentView = button;anchor.orderFront(nil)
        panel.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        defer { panel.close();anchor.close() }
        func verify(_ label:String) async throws {
            // Geometry reports arrive asynchronously after hosting/layout settles.
            // Keep the same assertions, but wait for the actual rendered state.
            var measured=(document:CGFloat(0),expected:CGFloat(0),panel:CGFloat(0),top:CGFloat(0))
            for _ in 0..<20 {
                try await Task.sleep(nanoseconds:100_000_000)
                hosting.view.layoutSubtreeIfNeeded()
                let expected=ceil(hosting.sizeThatFits(in:NSSize(width:380,height:1600)).height)
                let scroll=hosting.view.enclosingScrollView!
                measured=(hosting.view.frame.height,expected,panel.contentSize.height,scroll.contentView.bounds.minY)
                if abs(measured.document-expected)<=1 && abs(measured.panel-min(expected,580))<=1 && measured.top==0 { return }
            }
            fputs("Panel layout \(label): document=\(measured.document) expected=\(measured.expected) panel=\(measured.panel) top=\(measured.top)\n",stderr)
            preconditionFailure("Panel layout did not settle within two seconds")
        }
        try await verify("initial messages")
        let scroll = hosting.view.enclosingScrollView!
        precondition(!scroll.drawsBackground && !scroll.contentView.drawsBackground,
                     "The content must not cover the native panel material")
        if #available(macOS 26.0, *) {
            let glass = scroll.window?.contentView?.subviews.compactMap { $0 as? NSGlassEffectView }
            precondition(glass?.count == 1 && glass?.first?.contentView === scroll,
                         "The real status panel must keep one glass surface around the scroll view")
        }
        scroll.contentView.scroll(to:NSPoint(x:0,y:75));scroll.reflectScrolledClipView(scroll.contentView)
        model.reminders.setMessagesEnabled(false)
        try await verify("messages disabled after scrolling")
        model.panelSettings.showDailyTokenUsage = false
        try await verify("chart hidden")
        model.panelSettings.showDailyTokenUsage = true
        try await verify("chart restored")
        model.reminders.setMessagesEnabled(true)
        try await verify("messages restored")
        model.now = model.now.addingTimeInterval(3*86_400)
        try await verify("messages expired")
        model.refreshing = true
        try await verify("quota refresh without layout change")
        func shareButtons(_ view:NSView) -> [UsageShareControl] {
            if let button = view as? UsageShareControl { return [button] }
            return view.subviews.flatMap { shareButtons($0) }
        }
        model.panelSettings.quickUsageShare = true
        let weekly = model.window!
        let short = LimitWindow(usedPercent:12,windowDurationMins:300,resetsAt:model.now.addingTimeInterval(7200).timeIntervalSince1970)
        func limits(_ primary:LimitWindow, _ secondary:LimitWindow?) -> UsageResponse {
            UsageResponse(rateLimits:LimitBucket(limitId:"codex",limitName:nil,primary:primary,secondary:secondary,planType:"demo"),
                          rateLimitsByLimitId:nil,rateLimitResetCredits:nil)
        }
        model.usage=limits(short,weekly)
        try await verify("dual quota")
        precondition(model.window == weekly && model.entries.count == 2,"Prefer the weekly window on first load")
        model.selection=1
        try await verify("selected 5h")
        precondition(model.window == short)
        let buttons = shareButtons(hosting.view)
        precondition(buttons.count == 2 && buttons.allSatisfy { $0.image != nil && $0.isEnabled },
                     "Both buttons stay visible on the five-hour window")
        precondition(buttons.contains { $0.toolTip?.contains(short.label) == true })
        model.usage=limits(weekly,short)
        try await verify("reordered response")
        precondition(model.window == short,"A refresh must keep the selected period")
        buttons[0].setHovered(true)
        buttons[1].showCopied()
        panel.close()
        precondition(buttons.allSatisfy { $0.symbolName == "square.and.arrow.up" && $0.image != nil },
                     "Closing a retained panel must discard all hover and success feedback")
        panel.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        model.selection=0
        model.usage=limits(weekly,nil)
        try await verify("weekly only")
        precondition(shareButtons(hosting.view).count == 2 && model.window == weekly)
        model.usage=nil
        try await verify("loading")
        let loading = shareButtons(hosting.view)
        precondition(loading.count == 2 && loading.contains { !$0.isEnabled && $0.image != nil },
                     "Loading must leave a visible but disabled quota icon")
        print("Native panel layout checks passed: initial size, scroll recovery, messages off/on, chart off/on, expiry and refresh")
    }
}
