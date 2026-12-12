import SwiftUI
import AppKit

struct UsageView: View {
    @ObservedObject var model: AppModel
    var settings: () -> Void
    var openChallenge: () -> Void = {}
    var sharePresentationChanged: (Bool) -> Void = { _ in }
    var contentHeightChanged: (CGFloat) -> Void = { _ in }
    var messagePresentationChanged: (Bool) -> Void = { _ in }
    @ObservedObject var updates: UpdateManager = .shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let quota = UsageQuotaSummary(window:model.window,credits:model.credits,now:model.now)
        let entries = model.entries
        let title = entries.indices.contains(model.selection) ? entries[model.selection].0 :
            entries.first?.0 ?? L("额度概览", "Usage overview")
        VStack(spacing:14) {
            MessageCenterView(manager:model.reminders,now:model.now,openChallenge:openChallenge,
                presentationChanged:messagePresentationChanged)
            HStack {
                if entries.count > 1 {
                    Menu {
                        Picker(L("顶栏显示", "Menu bar display"),selection:$model.selection) {
                            ForEach(Array(entries.enumerated()),id:\.offset) { index,entry in Text(entry.0).tag(index) }
                        }.labelsHidden()
                    } label: {
                        HStack(spacing:6) {
                            Text(title)
                                .font(.system(size:16,weight:.semibold)).lineLimit(1)
                            Image(systemName:"chevron.down").font(.system(size:11,weight:.semibold))
                        }.frame(minHeight:UsageShareButton.side).contentShape(Rectangle())
                    }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                        .accessibilityLabel(L("顶栏显示", "Menu bar display")).accessibilityValue(title)
                } else {
                    Text(title)
                        .font(.system(size:16,weight:.semibold))
                }
                Spacer(minLength:8)
                if model.panelSettings.showWeeklyShareButton, model.window?.isWeekly == true {
                    UsageShareButton(content:.weekly(quota),now:model.now,dark:scheme == .dark,
                        quickCopy:model.panelSettings.quickUsageShare,presentationChanged:sharePresentationChanged)
                        .frame(width:UsageShareButton.side,height:UsageShareButton.side)
                        .usagePreviewAnchor(.target(.weeklySharing))
                }
            }.frame(minHeight:UsageShareButton.side)
            quota
            if model.panelSettings.showResetDetails {
                Divider()
                ResetCreditDetailsView(model:model)
                    .usagePreviewAnchor(.target(.resets))
            }
            if let error = model.error {
                Text(error).font(.system(size:12)).foregroundStyle(BuddyPalette.secondary).fixedSize(horizontal:false,vertical:true)
                if model.usage == nil {
                    Button(L("打开 ChatGPT / Codex 登录", "Open ChatGPT / Codex")) {
                        for name in ["ChatGPT","Codex"] {
                            let url = URL(fileURLWithPath:"/Applications/\(name).app")
                            if FileManager.default.fileExists(atPath:url.path) { NSWorkspace.shared.open(url);break }
                        }
                    }.buttonStyle(.link)
                }
            }
            if model.panelSettings.showDailyTokenUsage {
                Divider()
                DailyUsageChart(statistics:model.statistics,refreshing:model.statisticsRefreshing,now:model.now,days:model.panelSettings.dailyTokenRange.rawValue,
                    allowsSharing:model.panelSettings.showUsageShareButton,quickShare:model.panelSettings.quickUsageShare,sharePresentationChanged:sharePresentationChanged)
                if let error = model.statisticsError {
                    Text(error).font(.system(size:12)).foregroundStyle(BuddyPalette.secondary).frame(maxWidth:.infinity,alignment:.leading)
                }
                UsageStatisticsRow(statistics:model.statistics)
            }
            Divider()
            HStack(spacing: 6) {
                action("arrow.clockwise", L("刷新额度和统计", "Refresh quota and statistics")) { model.refresh() }
                    .disabled(model.refreshing || model.statisticsRefreshing)
                HStack(spacing:5) {
                    Circle().fill(model.stale ? BuddyPalette.scenario : model.updated == nil ? BuddyPalette.muted : BuddyPalette.positive)
                        .frame(width:6,height:6).accessibilityHidden(true)
                    Text(model.refreshing ? L("更新中…", "Updating…") : model.stale ? L("待更新", "Out of date") : model.updated == nil ? L("连接中", "Connecting") : L("已同步", "Up to date"))
                    if let date = model.updated { Text(date,style:.time).monospacedDigit() }
                }.font(.system(size:12,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                Spacer()
                PanelUpdateButton(updates:updates)
                action("gearshape", L("打开主面板", "Open main window"),perform:settings)
                action("power", L("退出", "Quit")) { NSApp.terminate(nil) }
            }.padding(.horizontal,-5)
        }.padding(.horizontal,20).padding(.top,18).padding(.bottom,12)
            .frame(width:380).fixedSize(horizontal:false,vertical:true)
            .foregroundStyle(BuddyPalette.ink)
            // QuotaPanel owns the single native glass surface behind the scroll view.
            .background {
                if reduceTransparency || contrast == .increased { BuddyPalette.surface }
            }
            .background(GeometryReader { geometry in
                Color.clear
                    .onAppear { contentHeightChanged(geometry.size.height) }
                    .onChange(of:geometry.size.height) { height in contentHeightChanged(height) }
            })
    }

    private func action(_ symbol: String, _ title: String, perform: @escaping () -> Void) -> some View {
        Button(action:perform) {
            Image(systemName:symbol).font(.system(size:15,weight:.medium))
                .frame(width:29,height:29).contentShape(Circle())
        }
        .buttonStyle(.borderless).help(title).accessibilityLabel(title)
    }
}

// This same quota summary renders in the panel and in shared weekly images.
struct UsageQuotaSummary: View {
    let window: LimitWindow?
    let credits: Int?
    let now: Date
    @Environment(\.colorScheme) private var scheme

    private var resetTime: String {
        guard let date = window?.resetDate else { return L("暂无数据", "Not available") }
        let formatter = DateFormatter();formatter.locale = .autoupdatingCurrent;formatter.timeZone = .autoupdatingCurrent
        formatter.dateStyle = .medium;formatter.timeStyle = .short
        return formatter.string(from:date)
    }

    var body: some View {
        VStack(spacing:8) {
            HStack(spacing:24) {
                DuoIcon(window:window,credits:credits,now:now,compact:true)
                VStack(alignment:.leading,spacing:10) {
                    VStack(alignment:.leading,spacing:0) {
                        Text(L("剩余额度", "Remaining quota")).font(.system(size:13,weight:.medium))
                            .foregroundStyle(BuddyPalette.secondary)
                        HStack(alignment:.firstTextBaseline,spacing:5) {
                            Text(window.map { String(format:"%.0f",$0.remaining) } ?? "—")
                                .font(.system(size:53,weight:.bold)).monospacedDigit().tracking(1)
                            if window != nil { Text("%").font(.system(size:28,weight:.semibold)) }
                        }
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(Color(nsColor:BuddyBrand.quotaInk(dark:scheme == .dark)))
                    }.accessibilityElement(children:.combine)
                    Divider()
                    HStack(alignment:.firstTextBaseline,spacing:7) {
                        Text(credits.map(String.init) ?? "—").font(.system(size:23,weight:.semibold)).monospacedDigit()
                        Text(L("次可用重置", "Available resets")).font(.system(size:12,weight:.medium))
                            .foregroundStyle(BuddyPalette.secondary)
                    }.accessibilityElement(children:.combine)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack(spacing:7) {
                Image(systemName:"calendar.badge.clock").foregroundStyle(BuddyPalette.accent).accessibilityHidden(true)
                Text(L("下次重置", "Next reset")).foregroundStyle(BuddyPalette.secondary)
                Spacer(minLength:8)
                Text(resetTime).fontWeight(.semibold).monospacedDigit().multilineTextAlignment(.trailing)
            }.font(.system(size:13,weight:.medium)).padding(.horizontal,11).padding(.vertical,9)
                .background(BuddyPalette.accent.opacity(scheme == .dark ? 0.11 : 0.07),in:RoundedRectangle(cornerRadius:11))
                .accessibilityElement(children:.combine)
        }
    }
}

struct UsageStatisticsRow: View {
    var statistics: UsageStatistics?
    var body: some View {
        let s = statistics
        return HStack(alignment:.top,spacing:6) {
            metric(StatisticsFormat.tokens(s?.lifetimeTokens),L("累计 Token", "Lifetime\ntokens"))
            metric(StatisticsFormat.tokens(s?.peakDailyTokens),L("单日峰值", "Peak\nday"))
            metric(StatisticsFormat.duration(s?.longestRunningTurnSec),L("最长任务", "Longest\ntask"))
            metric(StatisticsFormat.days(s?.longestStreakDays),L("最长连续", "Longest\nstreak"))
            metric(StatisticsFormat.days(s?.currentStreakDays),L("当前连续", "Current\nstreak"))
        }.frame(maxWidth:.infinity)
    }
    private func metric(_ value: String, _ title: String) -> some View {
        VStack(spacing:5) {
            Text(value).font(.system(size:14,weight:.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.system(size:11,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                .multilineTextAlignment(.center).lineLimit(2)
                .fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity)
            .accessibilityElement(children:.ignore).accessibilityLabel("\(title.replacingOccurrences(of:"\n",with:" ")): \(value)")
    }
}
