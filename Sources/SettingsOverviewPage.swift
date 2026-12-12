import AppKit
import SwiftUI

struct SettingsOverviewPage: View {
    @ObservedObject var settings: PanelSettings
    @ObservedObject var reminders: ResetReminderManager
    @StateObject private var preview = UsagePreviewModel()
    @State private var previewHighlight = UsagePreviewHighlight()
    var previewFramesChanged: ([UsagePreviewAnchor: CGRect]) -> Void = { _ in }
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        overview.onAppear { preview.apply(UsagePreviewStyle(settings:settings, reminders:reminders)) }
            .onChange(of:UsagePreviewStyle(settings:settings, reminders:reminders)) { preview.apply($0) }
    }
    private var overview: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment:.leading,spacing:32) {
                    Group {
                        if geometry.size.width >= 1066 {
                            UsageOverviewColumns {
                                leftControls.frame(width:270)
                                previewColumn
                                panelControls.frame(width:300)
                            }
                        } else {
                            HStack(alignment:UsagePreviewAlignment.menuTop,spacing:36) {
                                VStack(spacing:22) { leftControls;panelControls }.frame(width:270)
                                    .alignmentGuide(UsagePreviewAlignment.menuTop) { $0[.top] }
                                previewColumn
                            }
                        }
                    }.frame(maxWidth:.infinity,minHeight:max(0,geometry.size.height-40),alignment:.center)
                        .environment(\.usagePreviewEnabled,true)
                        .overlayPreferenceValue(UsagePreviewAnchors.self) { anchors in
                            GeometryReader { proxy in
                                UsagePreviewLines(frames:anchors.mapValues { proxy[$0] },highlight:previewHighlight,framesChanged:previewFramesChanged)
                            }
                        }
                }.padding(.horizontal,28).padding(.vertical,20).frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }
    private var leftControls: some View {
        VStack(spacing:18) {
            menuControls
            shareControls
        }
    }
    private var previewColumn: some View {
        VStack(spacing:16) {
            Label(L("模拟数据预览", "Sample data preview"), systemImage:"eye")
                .font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary)
                .frame(maxWidth:.infinity,alignment:.leading)
            UsagePreviewCanvas(model:preview.model,updates:preview.updates)
        }.frame(width:380)
    }
    private var menuControls: some View {
        VStack(alignment:.leading,spacing:16) {
            BuddySectionTitle(title:L("顶栏主题", "Menu bar theme"),symbol:"menubar.rectangle")
            control(.theme) {
                HStack(spacing:10) {
                    ForEach(MenuBarTheme.allCases) { theme in
                        themeOption(theme)
                    }
                }
            }
            Divider()
            control(.display) {
                VStack(alignment:.leading,spacing:16) {
                    Text(L("显示内容", "Display")).font(.system(size:14,weight:.semibold))
                    SettingsSegments(labels:[L("时间", "Time"),L("百分比", "Percentage")],selection:Binding(
                        get:{settings.menuShowsPercentage ? 1 : 0},set:{settings.menuShowsPercentage = $0 == 1}),
                        accessibilityLabel:L("显示内容", "Display")).frame(height:30)
                }
            }
        }.padding(18).buddySurface()
            .usagePreviewAnchor(.layout(.menuControls))
    }
    private func themeOption(_ theme: MenuBarTheme) -> some View {
        let selected = settings.menuBarTheme == theme
        let shape = RoundedRectangle(cornerRadius:13,style:.continuous)
        return Button { settings.menuBarTheme = theme } label: {
            VStack(spacing:9) {
                Image(nsImage:DuoDrawing.image(size:NSSize(width:60,height:48),
                    window:preview.model.window,credits:preview.model.credits,now:preview.model.now,
                    menu:true,dark:colorScheme == .dark,menuShowsPercentage:settings.menuShowsPercentage,
                    menuTheme:theme))
                    .frame(width:60,height:48).accessibilityHidden(true)
                Text(theme.title).font(.system(size:13,weight:.medium))
                    .foregroundStyle(selected ? BuddyPalette.accent : BuddyPalette.ink)
            }.frame(maxWidth:.infinity).frame(height:110)
                .background(selected ? BuddyPalette.selection : BuddyPalette.inset,in:shape)
                .overlay(shape.strokeBorder(selected ? BuddyPalette.accent : BuddyPalette.hairline,lineWidth:selected ? 1.5 : 1))
                .overlay(alignment:.topTrailing) {
                    if selected {
                        Image(systemName:"checkmark.circle.fill").font(.system(size:14,weight:.medium))
                            .foregroundStyle(BuddyPalette.accent).padding(7).accessibilityHidden(true)
                    }
                }
                .contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel(theme.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func rangeSelector(_ label:String, identifier:String, days:[Int], selected:Int,
                               title:(Int) -> String, set:@escaping (Int) -> Void) -> some View {
        HStack(spacing:8) {
            Text(label).font(.system(size:13,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
            Spacer(minLength:0)
            BuddyChoiceMenu(choices:days.map { .init(id:String($0),title:title($0)) },
                            selectedID:String(selected),label:label,identifier:identifier) { id in
                if let day=Int(id),days.contains(day) { set(day) }
            }.frame(width:AppLanguage.chinese ? 120 : 142,height:32)
        }
    }

    private var panelControls: some View {
        VStack(alignment:.leading,spacing:14) {
            BuddySectionTitle(title:L("展开面板", "Panel"),symbol:"rectangle.topthird.inset.filled")
            control(.messages) {
                VStack(spacing:14) {
                    overviewToggle(L("消息通知", "Messages"),selection:Binding(
                        get:{reminders.messagesEnabled},set:{reminders.setMessagesEnabled($0)}))
                    Divider()
                    VStack(spacing:12) {
                        overviewToggle(L("重置提醒", "Reset reminders"),selection:Binding(
                            get:{reminders.resetMessagesEnabled},set:{reminders.setResetMessagesEnabled($0)}))
                        overviewToggle(L("活动消息", "Activity messages"),selection:Binding(
                            get:{reminders.activityMessagesEnabled},set:{reminders.setActivityMessagesEnabled($0)}))
                    }.padding(.leading,14).disabled(!reminders.messagesEnabled)
                }
            }
            Divider()
            control(.resets) {
                VStack(alignment:.leading,spacing:16) {
                    overviewToggle(L("重置明细", "Reset details"),selection:$settings.showResetDetails)
                    Divider()
                    Text(L("显示范围", "Show")).font(.system(size:12)).foregroundStyle(.secondary)
                    SettingsSegments(labels:[L("全部", "All"),L("最近到期", "Upcoming")],selection:Binding(
                        get:{settings.resetDetailsOnlySoonest ? 1 : 0},set:{settings.resetDetailsOnlySoonest = $0 == 1}),
                        accessibilityLabel:L("重置明细展示范围", "Reset detail range")).frame(height:30).disabled(!settings.showResetDetails)
                    if settings.resetDetailsOnlySoonest && settings.showResetDetails {
                        rangeSelector(L("到期范围","Expiry window"), identifier:"reset-expiry-range-settings",
                            days:[1,3,7,14,30],selected:settings.resetExpiryWindowDays,
                            title:{ L("未来 \($0) 天","Next \($0) days") }) { settings.resetExpiryWindowDays=$0 }
                    }
                }
            }
            Divider()
            control(.chart) {
                VStack(alignment:.leading,spacing:12) {
                    overviewToggle(DailyUsageChart.title,selection:$settings.showDailyTokenUsage)
                    if settings.showDailyTokenUsage {
                        Divider()
                        rangeSelector(L("时间范围","Date range"),identifier:"daily-token-range-settings",
                            days:DailyTokenRange.allCases.map(\.rawValue),selected:settings.dailyTokenRange.rawValue,
                            title:DailyTokenRange.label(days:)) { days in
                                if let range=DailyTokenRange(rawValue:days) { settings.dailyTokenRange=range }
                            }
                    }
                }
            }
        }.padding(18).buddySurface()
            .usagePreviewAnchor(.layout(.panelControls))
    }
    private var shareControls: some View {
        VStack(alignment:.leading,spacing:8) {
            ShareSettingsHeading(quickCopy:settings.quickUsageShare)
                .font(.system(size:18,weight:.semibold))
                .padding(.bottom,4)
            overviewToggle(L("每周额度", "Weekly limit"),selection:$settings.showWeeklyShareButton)
                .usagePreviewAnchor(.control(.weeklySharing))
                .onHover { previewHighlight.setHovered($0 ? .weeklySharing : nil) }
            overviewToggle(DailyUsageChart.title,selection:$settings.showUsageShareButton)
                .disabled(!settings.showDailyTokenUsage)
                .usagePreviewAnchor(.control(.sharing))
                .onHover { previewHighlight.setHovered($0 ? .sharing : nil) }
            Divider()
            overviewToggle(L("直接复制图片", "Copy image directly"),selection:$settings.quickUsageShare)
                .disabled(!settings.showWeeklyShareButton && !(settings.showDailyTokenUsage && settings.showUsageShareButton))
        }.padding(18).frame(maxWidth:.infinity,alignment:.leading)
            .buddySurface()
    }
    private func overviewToggle(_ title: String,selection: Binding<Bool>) -> some View {
        HStack(spacing:12) {
            Text(title).font(.system(size:14,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading)
            Toggle(title,isOn:selection).labelsHidden().toggleStyle(OverviewSwitchStyle(title:title))
        }.frame(minHeight:32)
    }
    private func control<Content: View>(_ part: UsagePreviewPart,@ViewBuilder content: () -> Content) -> some View {
        content().frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,4)
            .contentShape(Rectangle())
            .usagePreviewAnchor(.control(part)).onHover { previewHighlight.setHovered($0 ? part : nil) }
    }
}

private struct ShareSettingsHeading: View {
    let quickCopy: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var highlighting = false
    @State private var cue: Task<Void,Never>?

    var body: some View {
        Label {
            Text(L("分享", "Sharing"))
        } icon: {
            ZStack {
                Image(systemName:"square.and.arrow.up").foregroundStyle(BuddyPalette.accent).opacity(highlighting ? 0 : 1)
                Image(systemName:"doc.on.doc").foregroundStyle(Color.white).opacity(highlighting ? 1 : 0)
            }
            .font(.system(size: 15, weight: .semibold)).frame(width:30,height:30)
            .background(highlighting ? BuddyPalette.solid : BuddyPalette.accent.opacity(0.10),
                        in: RoundedRectangle(cornerRadius:9))
            .animation(reduceMotion ? nil : .easeInOut(duration:UsageShareMotion.fadeDuration),value:highlighting)
            .accessibilityHidden(true)
        }
        .onChange(of:quickCopy) { enabled in
            cue?.cancel()
            highlighting = enabled
            guard enabled else { cue = nil;return }
            cue = Task {
                do { try await Task.sleep(nanoseconds:UsageShareMotion.modeCueDuration) }
                catch { return }
                highlighting = false
                cue = nil
            }
        }
        .onDisappear {
            cue?.cancel()
            cue = nil
            highlighting = false
        }
    }
}

private struct UsageOverviewColumns: Layout {
    private let menuWidth: CGFloat = 270
    private let previewWidth: CGFloat = 380
    private let panelWidth: CGFloat = 300
    private let spacing: CGFloat = 30
    private struct Placement {
        let size: CGSize
        let menuY: CGFloat
        let panelY: CGFloat
        let top: CGFloat
    }
    private func measure(_ proposal: ProposedViewSize,subviews: Subviews) -> Placement? {
        guard subviews.count == 3 else { return nil }
        let menu = subviews[0].sizeThatFits(.init(width:menuWidth,height:nil))
        let preview = subviews[1].dimensions(in:.init(width:previewWidth,height:nil))
        let panel = subviews[2].sizeThatFits(.init(width:panelWidth,height:nil))
        let menuY = preview[UsagePreviewAlignment.menuTop]
        let panelY = preview[UsagePreviewAlignment.panelCenter] - panel.height / 2
        let top = min(0,min(menuY,panelY))
        let bottom = max(preview.height,max(menuY + menu.height,panelY + panel.height))
        let width = menuWidth + previewWidth + panelWidth + 2 * spacing
        let offeredWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? width
        return .init(size:.init(width:max(width,offeredWidth),height:bottom - top),
                     menuY:menuY,panelY:panelY,top:top)
    }
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize {
        measure(proposal,subviews:subviews)?.size ?? .zero
    }
    func placeSubviews(in bounds: CGRect,proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) {
        guard let value = measure(proposal,subviews:subviews) else { return }
        let width = menuWidth + previewWidth + panelWidth + 2 * spacing
        let x = bounds.minX + (bounds.width - width) / 2
        let y = bounds.minY - value.top
        subviews[0].place(at:.init(x:x,y:y + value.menuY),anchor:.topLeading,
                          proposal:.init(width:menuWidth,height:nil))
        subviews[1].place(at:.init(x:x + menuWidth + spacing,y:y),anchor:.topLeading,
                          proposal:.init(width:previewWidth,height:nil))
        subviews[2].place(at:.init(x:x + menuWidth + previewWidth + 2 * spacing,y:y + value.panelY),anchor:.topLeading,
                          proposal:.init(width:panelWidth,height:nil))
    }
}
