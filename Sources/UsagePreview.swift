import AppKit
import SwiftUI

enum UsagePreviewPart: String, CaseIterable, Hashable {
    case theme, display, messages, resets, chart, sharing, weeklySharing, menu
}
enum UsagePreviewAnchor: Hashable {
    case control(UsagePreviewPart), target(UsagePreviewPart)
    case layout(UsagePreviewLayoutRegion)
}
enum UsagePreviewLayoutRegion: Hashable {
    case menuControls, menuPreview, panelControls, panelPreview
}
enum UsagePreviewAlignment {
    private enum MenuTop: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat { dimensions[.top] }
    }
    private enum PanelCenter: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat { dimensions[VerticalAlignment.center] }
    }
    static let menuTop = VerticalAlignment(MenuTop.self)
    static let panelCenter = VerticalAlignment(PanelCenter.self)
}
private struct UsagePreviewEnabled: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var usagePreviewEnabled: Bool {
        get { self[UsagePreviewEnabled.self] }
        set { self[UsagePreviewEnabled.self] = newValue }
    }
}
struct UsagePreviewAnchors: PreferenceKey {
    static var defaultValue: [UsagePreviewAnchor: Anchor<CGRect>] = [:]
    static func reduce(value: inout [UsagePreviewAnchor: Anchor<CGRect>], nextValue: () -> [UsagePreviewAnchor: Anchor<CGRect>]) {
        value.merge(nextValue(),uniquingKeysWith:{ _, next in next })
    }
}
private struct UsagePreviewAnchorModifier: ViewModifier {
    let key: UsagePreviewAnchor
    @Environment(\.usagePreviewEnabled) private var enabled
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.transformAnchorPreference(key:UsagePreviewAnchors.self,value:.bounds) { value,anchor in value[key] = anchor } }
        else { content }
    }
}
extension View {
    func usagePreviewAnchor(_ key: UsagePreviewAnchor) -> some View { modifier(UsagePreviewAnchorModifier(key:key)) }
}

struct UsagePreviewConnection: Identifiable {
    let id: UsagePreviewPart
    let start: CGPoint
    let end: CGPoint
    let panel: CGRect?

    // Sharing switches sit across the entire preview from their buttons.
    // Let the line pass behind the contents, showing only the left inset
    // and the free space next to the button (above the date range for daily).
    var shareClip: Path? {
        guard let panel, id == .sharing || id == .weeklySharing else { return nil }
        let gutter = CGRect(x:start.x-2, y:min(start.y,end.y)-2,
                            width:panel.minX+12-start.x+2, height:abs(end.y-start.y)+4)
        let arrival = id == .sharing
            ? CGRect(x:end.x-10, y:end.y-10, width:12, height:12)
            : CGRect(x:end.x-42, y:end.y-9, width:44, height:18)
        return Path { path in
            path.addRect(gutter)
            path.addRect(arrival)
        }
    }

    var path: Path {
        Path { path in
            path.move(to:start)
            if id == .sharing {
                // Leave the setting horizontally and arrive at the top of
                // the share button without a corner or a drop across its label.
                let first = CGPoint(x:start.x+32,y:start.y)
                let second = CGPoint(x:end.x,y:end.y-max(28,(start.y-end.y)*0.25))
                path.addCurve(to:end,control1:first,control2:second)
            } else if id == .weeklySharing, let panel {
                let turn = (start.x+panel.minX)/2
                path.addCurve(to:end,control1:CGPoint(x:turn,y:start.y),control2:CGPoint(x:panel.minX+12,y:end.y))
            } else {
                let middle = (start.x + end.x) / 2
                path.addCurve(to:end,control1:CGPoint(x:middle,y:start.y),control2:CGPoint(x:middle,y:end.y))
            }
        }
    }
}
enum UsagePreviewConnections {
    // Both menu controls address the same rendered glyph. Missing targets never get a fallback line.
    static func resolve(_ frames: [UsagePreviewAnchor: CGRect]) -> [UsagePreviewConnection] {
        UsagePreviewPart.allCases.compactMap { part in
            let target: UsagePreviewPart = part == .theme || part == .display ? .menu : part
            guard let control = frames[.control(part)], let region = frames[.target(target)],
                  control.width > 0, region.width > 0 else { return nil }
            if part == .sharing || part == .weeklySharing {
                guard let panel = frames[.layout(.panelPreview)], panel.width > 0 else { return nil }
            }
            let fromLeft = control.midX < region.midX
            let start = CGPoint(x:fromLeft ? control.maxX : control.minX,y:control.midY)
            let end = part == .sharing ? CGPoint(x:region.midX,y:region.minY)
                : CGPoint(x:fromLeft ? region.minX : region.maxX,y:region.midY)
            return UsagePreviewConnection(id:part,start:start,end:end,panel:frames[.layout(.panelPreview)])
        }
    }
}
@MainActor final class UsagePreviewHighlight: ObservableObject {
    @Published private(set) var part: UsagePreviewPart? = .theme
    func setHovered(_ value: UsagePreviewPart?) {
        let next = value ?? .theme
        if next != part { part = next }
    }
}
struct UsagePreviewLines: View {
    let frames: [UsagePreviewAnchor: CGRect]
    @ObservedObject var highlight: UsagePreviewHighlight
    var framesChanged: ([UsagePreviewAnchor: CGRect]) -> Void = { _ in }
    var body: some View {
        ZStack {
            ForEach(UsagePreviewConnections.resolve(frames)) { link in
                let color = highlight.part == link.id ? BuddyPalette.accent.opacity(0.86) : BuddyPalette.muted.opacity(0.28)
                let stroke = link.path.stroke(color,style:StrokeStyle(lineWidth:1,lineCap:.round,lineJoin:.round))
                if let clip = link.shareClip { stroke.mask(alignment:.topLeading) { clip } } else { stroke }
                Circle().fill(color).frame(width:4,height:4).position(link.start)
                Circle().fill(color).frame(width:4,height:4).position(link.end)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
            .onAppear { framesChanged(frames) }.onChange(of:frames) { framesChanged($0) }
    }
}

// All preview data and preferences stay in memory. The sample model is never started.
final class UsagePreviewPreferences: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values.removeValue(forKey:key) }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func integer(forKey key: String) -> Int { values[key] as? Int ?? 0 }
    override func double(forKey key: String) -> Double { values[key] as? Double ?? 0 }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    override func dictionaryRepresentation() -> [String: Any] { values }
}
struct UsagePreviewStyle: Equatable {
    let theme: MenuBarTheme
    let percentage, messages, resets, activities, details, soonest, chart, sharing, weeklySharing, quickShare: Bool
    let expiryDays: Int
    let dailyTokenRange: DailyTokenRange
    @MainActor init(_ model: AppModel) {
        self.init(settings: model.panelSettings, reminders: model.reminders)
    }

    @MainActor init(settings: PanelSettings, reminders: ResetReminderManager) {
        theme = settings.menuBarTheme
        percentage = settings.menuShowsPercentage
        messages = reminders.messagesEnabled
        resets = reminders.resetMessagesEnabled
        activities = reminders.activityMessagesEnabled
        details = settings.showResetDetails
        soonest = settings.resetDetailsOnlySoonest
        expiryDays = settings.resetExpiryWindowDays
        chart = settings.showDailyTokenUsage
        sharing = settings.showUsageShareButton
        weeklySharing = settings.showWeeklyShareButton
        quickShare = settings.quickUsageShare
        dailyTokenRange = settings.dailyTokenRange
    }
}
private func usagePreviewDate() -> Date {
    var calendar = Calendar(identifier:.gregorian);calendar.timeZone = .autoupdatingCurrent
    return calendar.date(from:DateComponents(year:2026,month:10,day:9,hour:21,minute:0))!
}
@MainActor final class UsagePreviewModel: ObservableObject {
    let model: AppModel
    let updates: UpdateManager
    private var appliedStyle: UsagePreviewStyle?
    init(now: Date = usagePreviewDate()) {
        let preferences = UsagePreviewPreferences()
        model = AppModel(preferences:preferences,client:UsageClient(credentialProvider:{ nil }))
        updates = UpdateManager(defaults:preferences,repository:"")
        model.useDemo();model.now = now;model.updated = now;model.statisticsUpdated = now
        model.usage = UsageResponse(rateLimits:LimitBucket(limitId:"codex",limitName:nil,
            primary:LimitWindow(usedPercent:32,windowDurationMins:10080,resetsAt:now.addingTimeInterval(57*3_600).timeIntervalSince1970),
            secondary:nil,planType:"sample"),rateLimitsByLimitId:nil,rateLimitResetCredits:ResetCredits(availableCount:3))
        model.statistics = .demo(now:now);model.resetCreditDetails = .demo(now:now,count:3)
        model.reminders.useDemo(now:now,status:nil)
        model.reminders.setActivityMessages([ResetAnnouncement(id:"activity-preview",revision:1,type:"activity",status:.completed,
            publishedAt:min(now,Calendar.autoupdatingCurrent.date(bySettingHour:3,minute:15,second:0,of:now)!),
            expiresAt:now.addingTimeInterval(86_400),
            titleText:.init(zh:"Tibo 的 28 天挑战",en:"Tibo’s 28-day challenge"),
            bodyText:.init(zh:"第 4 天 · 即时调整方向与 Sol Ultrafast",en:"Day 4 · Instant steering and Sol Ultrafast"),
            sourceURL:URL(string:"https://x.com/thsottiaux/status/2108275041276420573"))])
    }
    func apply(_ style: UsagePreviewStyle) {
        guard style != appliedStyle else { return }
        let previous = appliedStyle
        appliedStyle = style
        // Only changed fields notify SwiftUI; appearance-only edits do not reset message state.
        if model.panelSettings.menuBarTheme != style.theme { model.panelSettings.menuBarTheme = style.theme }
        if model.panelSettings.menuShowsPercentage != style.percentage { model.panelSettings.menuShowsPercentage = style.percentage }
        if model.panelSettings.showResetDetails != style.details { model.panelSettings.showResetDetails = style.details }
        if model.panelSettings.resetDetailsOnlySoonest != style.soonest { model.panelSettings.resetDetailsOnlySoonest = style.soonest }
        if model.panelSettings.resetExpiryWindowDays != style.expiryDays { model.panelSettings.resetExpiryWindowDays = style.expiryDays }
        if model.panelSettings.showDailyTokenUsage != style.chart { model.panelSettings.showDailyTokenUsage = style.chart }
        if model.panelSettings.dailyTokenRange != style.dailyTokenRange { model.panelSettings.dailyTokenRange = style.dailyTokenRange }
        if model.panelSettings.showUsageShareButton != style.sharing { model.panelSettings.showUsageShareButton = style.sharing }
        if model.panelSettings.showWeeklyShareButton != style.weeklySharing { model.panelSettings.showWeeklyShareButton = style.weeklySharing }
        if model.panelSettings.quickUsageShare != style.quickShare { model.panelSettings.quickUsageShare = style.quickShare }
        model.reminders.setMessagesEnabled(style.messages)
        model.reminders.setResetMessagesEnabled(style.resets);model.reminders.setActivityMessagesEnabled(style.activities)
        if previous == nil || previous?.activities != style.activities {
            let resetSample = ResetAnnouncement(id:"preview-reset",revision:1,type:"message",status:.completed,
                publishedAt:model.now,expiresAt:model.now.addingTimeInterval(86_400),
                titleText:.init(zh:"额度重置已完成",en:"Quota reset complete"),
                bodyText:.init(zh:"可刷新查看当前额度。",en:"Refresh to see your current quota."))
            model.reminders.useDemo(now:model.now,status:nil,messages:style.activities ? [] : [resetSample])
        }
    }
}

/// The real popover already has an NSGlassEffectView. Embedded previews
/// need their own surface, behind the content and its hit regions.
struct PanelPreviewSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    private let shape = RoundedRectangle(cornerRadius:26,style:.continuous)

    var body: some View {
        Group {
            if reduceTransparency || contrast == .increased {
                shape.fill(BuddyPalette.surface).overlay(shape.strokeBorder(BuddyPalette.controlEdge))
            } else if #available(macOS 26.0, *) {
                // A light backing keeps the preview readable in snapshots
                // where the WindowServer material isn't composited.
                shape.fill(.clear).glassEffect(.regular,in:shape)
                    .background(shape.fill(BuddyPalette.surface.opacity(scheme == .dark ? 0.62 : 0.74)))
                    .overlay(shape.strokeBorder(.white.opacity(scheme == .dark ? 0.11 : 0.72),lineWidth:0.8))
            } else {
                shape.fill(.regularMaterial).overlay(shape.strokeBorder(BuddyPalette.hairline))
            }
        }
        .shadow(color:BuddyPalette.shadow.opacity(scheme == .dark ? 0.26 : 0.14),radius:14,y:6)
    }
}

struct UsagePreviewCanvas: View {
    @ObservedObject var model: AppModel
    let updates: UpdateManager
    @Environment(\.colorScheme) private var scheme
    private var clock: String {
        let formatter = DateFormatter();formatter.locale = .autoupdatingCurrent;formatter.timeZone = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter.string(from:model.now)
    }
    var body: some View {
        VStack(spacing:14) {
            HStack(spacing:14) {
                Image(nsImage:DuoDrawing.image(size:NSSize(width:30,height:24),window:model.window,credits:model.credits,
                    now:model.now,menu:true,dark:scheme == .dark,menuShowsPercentage:model.panelSettings.menuShowsPercentage,menuTheme:model.panelSettings.menuBarTheme))
                    .frame(width:34,height:28)
                    .background(Color.primary.opacity(0.08),in:Capsule())
                    .usagePreviewAnchor(.target(.menu))
                Spacer()
                Image(systemName:"wifi").font(.system(size:12))
                Image(systemName:"battery.100").font(.system(size:17))
                Text(clock).font(.system(size:12,weight:.medium)).monospacedDigit()
            }.padding(.horizontal,16).frame(width:380,height:40)
                .buddySurface(radius: 12, fill: BuddyPalette.raised)
                .accessibilityLabel(L("顶栏预览", "Menu bar preview"))
                .usagePreviewAnchor(.layout(.menuPreview))
                .alignmentGuide(UsagePreviewAlignment.menuTop) { $0[.top] }
            UsageView(model:model,settings:{},updates:updates)
                .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
                .background { PanelPreviewSurface() }
                .usagePreviewAnchor(.layout(.panelPreview))
                .alignmentGuide(UsagePreviewAlignment.panelCenter) { $0[VerticalAlignment.center] }
        }.allowsHitTesting(false).accessibilityElement(children:.combine)
            .accessibilityLabel(L("使用示例数据的效果预览", "Appearance preview using sample data"))
    }
}
