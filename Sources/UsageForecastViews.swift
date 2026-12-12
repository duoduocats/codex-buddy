import AppKit
import SwiftUI
import Charts

struct ForecastLayout {
    let size: CGSize
    var inspectorWidth: CGFloat { min(366, max(AppLanguage.chinese ? 266 : 286, size.width * 0.289)) }
    var compact: Bool { size.width < 955 || size.height < 705 }
    var short: Bool { size.height < 566 }
    var inset: CGFloat { compact ? 20 : 36 }
    var plotWidth: CGFloat { max(1, size.width - inspectorWidth - inset * 2) }
    var contentHeight: CGFloat { max(410, size.height) }
    var figureHeight: CGFloat { min(plotWidth * 0.537, contentHeight * (short ? 0.34 : 0.424)) }
    var stackToolbar: Bool { plotWidth < 610 || !AppLanguage.chinese }
    var plotHeight: CGFloat {
        // Reserve room for the two-line time axis and legend above the native page rail.
        let controls: CGFloat = short ? 98 : compact ? 139 : 195
        let toolbar: CGFloat = stackToolbar ? (short ? 32 : 40) : 0
        return max(short ? 140 : 166, contentHeight - figureHeight - controls - toolbar)
    }
}

@MainActor struct UsageForecastPage: View {
    @ObservedObject var state: UsageForecastPresentation
    @State private var hover = UsageForecastPlotHover()
    @State private var showingQuotaHistory = false

    var body: some View {
        GeometryReader { proxy in
            let layout = ForecastLayout(size: proxy.size)
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    mainColumn(layout)
                        .padding(.horizontal, layout.inset)
                        .frame(width: proxy.size.width - layout.inspectorWidth, alignment: .topLeading)
                    inspector(layout)
                        .frame(width: layout.inspectorWidth, alignment: .leading)
                }
                .frame(minHeight: layout.contentHeight, alignment: .top)
            }
            .overlayPreferenceValue(UsageForecastPlotAnchors.self) { anchors in
                UsageForecastHoverOverlay(hover:hover, comparison:state.comparison, anchor:anchors["plot"])
            }
            .onDisappear { hover.clear() }
            .onChange(of:state.selectedWindowID) { _ in hover.clear() }
            .onChange(of:state.extraResetEnabled) { _ in hover.clear() }
            .onChange(of:state.extraResetDate) { _ in hover.clear() }
        }
        .background(BuddyPalette.surface)
    }

    private func mainColumn(_ layout: ForecastLayout) -> some View {
        let amount = state.window?.remainingPercent
        let formatted = UsageForecastFormat.percent(amount,digits:0)
        let remainingLabel = state.waitingForUpdate || state.window?.state == .waiting
            ? L("上次剩余", "Last remaining") : L("当前剩余", "Remaining")
        return VStack(alignment: .leading, spacing: 0) {
            if layout.stackToolbar { toolbar.frame(height: layout.short ? 32 : 40) }
            ZStack(alignment: .topLeading) {
                ForecastQuotaFigure(digits: UsageForecastFormat.number(amount,digits:0), hasValue: amount != nil)
                    .frame(maxWidth: .infinity).frame(height: layout.figureHeight)
                    .allowsHitTesting(false).accessibilityHidden(true)
                if !layout.stackToolbar {
                    toolbar.frame(maxWidth: layout.plotWidth * 0.39, alignment: .leading)
                        .padding(.top, 10)
                }
            }
            HStack(spacing: layout.compact ? 10 : 18) {
                Text(remainingLabel + " " + formatted)
                    .font(.system(size:layout.compact ? 17 : 23,weight:.bold)).monospacedDigit()
                    .accessibilityIdentifier("usage-forecast-current-remaining")
                if let reset = state.regularReset {
                    Divider().frame(height:22)
                    Text(L("下次重置 ", "Next reset ") + UsageForecastFormat.date(reset))
                        .font(.system(size:layout.compact ? 15 : 20,weight:.medium))
                        .foregroundStyle(BuddyPalette.secondary).monospacedDigit()
                }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(height: layout.short ? 25 : 34).padding(.top, layout.short ? 4 : 8)
            comparisonSection(layout)
                .padding(.top, layout.short ? 26 : layout.compact ? 30 : 52)
        }
        .padding(.top, layout.short ? 2 : layout.compact ? 5 : 20)
        .padding(.bottom, layout.short ? 2 : 10)
    }

    private var toolbar: some View {
        HStack(spacing: 16) {
            UsageForecastWindowMenu(state:state)
            Divider().frame(height:22)
            Button { showingQuotaHistory = true } label: {
                Label(L("额度历史", "Quota history"), systemImage:"clock.arrow.circlepath")
                    .font(.system(size:17,weight:.medium)).fixedSize()
            }
            .buttonStyle(.plain).foregroundStyle(BuddyPalette.accent)
            .popover(isPresented:$showingQuotaHistory) {
                UsageForecastHistoryPopover(title:L("已记录额度", "Recorded quota"),rows:state.quotaHistoryRows)
            }
        }
    }

    private func comparisonSection(_ layout: ForecastLayout) -> some View {
        VStack(spacing: layout.short ? 10 : 26) {
            if let comparison=state.comparison {
                UsageForecastComparisonChart(state:state,comparison:comparison,hover:hover,short:layout.short)
                    .frame(height:layout.plotHeight)
                    .overlay(alignment:.topTrailing) {
                        if state.waitingForUpdate || state.estimateNeedsRefresh || (comparison.projectionBasis == .unavailable && state.window?.state != .exhausted) {
                            refreshAction.padding(10).background(BuddyPalette.raised, in:RoundedRectangle(cornerRadius:10))
                        }
                    }
            } else {
                VStack(spacing:12) {
                    if state.refreshing { ProgressView() }
                    refreshAction
                }.frame(maxWidth:.infinity,minHeight:layout.plotHeight)
            }
            if state.comparison != nil {
                HStack(spacing: layout.compact ? 18 : 32) {
                    legend(L("实际用量","Recorded"),color:BuddyPalette.history,dashed:false)
                    if state.comparison?.baselineSegments.isEmpty == false {
                        let label = state.comparison?.projectionBasis == .measured
                            ? L("常规预测","Regular forecast") : state.curveTitle
                        legend(label,color:BuddyPalette.line)
                    }
                    if state.extraResetEnabled && state.comparison?.scenarioSegments.isEmpty == false {
                        legend(L("模拟重置","Simulated reset"),color:BuddyPalette.scenario)
                    }
                }.frame(maxWidth:.infinity,minHeight:24)
            }
        }
    }

    private var refreshAction: some View {
        HStack(spacing:12) {
            Text(state.estimateNeedsRefresh ? state.exhaustionStatus : state.headline)
                .font(.system(size:14,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
            Button(L("刷新额度","Refresh quota")) { state.refresh() }.buttonStyle(.bordered).disabled(state.refreshing)
        }
    }

    private func legend(_ title: String, color: Color, dashed: Bool = true) -> some View {
        HStack(spacing:8) {
            Path { path in path.move(to:CGPoint(x:0,y:1));path.addLine(to:CGPoint(x:36,y:1)) }
                .stroke(color,style:StrokeStyle(lineWidth:2,dash:dashed ? [6,4] : [])).frame(width:36,height:2)
                .overlay(Circle().fill(color).frame(width:8,height:8)).accessibilityHidden(true)
            Text(title).font(.system(size:15,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func inspector(_ layout: ForecastLayout) -> some View {
        let height = layout.contentHeight
        let compact = layout.compact
        let padding: CGFloat = compact ? 16 : 30
        return VStack(alignment: .leading, spacing: 0) {
            timeReadout(state.comparison?.projectionBasis == .provisional
                        ? L("初步预计用完","Early estimate") : L("预计用完","Estimated depletion"),
                        date:state.expectedExhaustion, fallback:state.exhaustionStatus,
                        detail:state.baselineDetail, layout:layout, pace:state.paceSummary)
                .frame(minHeight:height * 0.24,alignment:.leading)
                .accessibilityIdentifier("usage-forecast-exhaustion")
            Divider()
            timeReadout(L("常规重置","Regular reset"), date:state.regularReset,
                        fallback: state.window == nil ? L("等待用量","Awaiting usage") : L("等待更新","Awaiting update"),
                        detail: state.regularReset == nil ? L("等待重置时间","Waiting for reset timing") : nil, layout:layout)
                .frame(minHeight:height * 0.24,alignment:.leading)
                .accessibilityIdentifier("usage-forecast-regular-reset")
            Divider()
            scenarioControls(layout)
                .frame(minHeight:height * 0.20,alignment:.leading)
            Divider()
            VStack(spacing: layout.short ? 4 : compact ? 14 : 23) {
                pace(L("常规预算","Regular budget"),value:state.baselineSafePercentPerHour,color:BuddyPalette.line,compact:compact)
                pace(L("模拟前预算","Pre-reset budget"),value:state.extraResetEnabled ? state.scenarioSafePercentPerHour : nil,
                     color:BuddyPalette.scenario,compact:compact)
            }
            .frame(minHeight:height * 0.18,alignment:.leading)
        }
        .padding(.horizontal, padding)
        .padding(.top, compact ? 8 : 31)
        .padding(.bottom, 8)
        .frame(maxWidth:.infinity,alignment:.leading)
    }

    private func timeReadout(_ title: String, date: Date?, fallback: String, detail: String?, layout: ForecastLayout, pace: String? = nil) -> some View {
        let compact = layout.compact
        return VStack(alignment:.leading,spacing:layout.short ? 3 : compact ? 6 : 10) {
            Text(title).font(.system(size:compact ? 19 : 25,weight:.semibold))
            if let date {
                Text(UsageForecastFormat.time(date))
                    .font(.system(size:layout.short ? 40 : compact ? 57 : 78,weight:.bold))
                    .tracking(-1.5).monospacedDigit().lineLimit(1).minimumScaleFactor(0.52)
                Text(UsageForecastFormat.weekday(date))
                    .font(.system(size:compact ? 15 : 21,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                if state.waitingForUpdate || state.window?.state == .waiting {
                    Text(L("上次记录","Last recorded")).font(BuddyLayout.caption).foregroundStyle(BuddyPalette.muted)
                } else if let pace {
                    Text(pace).font(BuddyLayout.caption).monospacedDigit().foregroundStyle(BuddyPalette.secondary)
                        .lineLimit(1).minimumScaleFactor(0.82)
                }
            } else {
                Text(fallback).font(.system(size:compact ? 23 : 29,weight:.semibold))
                    .lineLimit(2).minimumScaleFactor(0.72)
                if let detail { Text(detail).font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary) }
            }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .fixedSize(horizontal:false, vertical:true)
        .accessibilityElement(children:.combine)
    }

    private func scenarioControls(_ layout: ForecastLayout) -> some View {
        let compact = layout.compact
        let title = L("额外重置（模拟）", "Extra reset (scenario)")
        return VStack(alignment:.leading,spacing:layout.short ? 6 : compact ? 10 : 15) {
            HStack(spacing:6) {
                Text(title).font(.system(size:compact || !AppLanguage.chinese ? 16 : 21,weight:.semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength:0)
                Toggle(title,isOn:$state.extraResetEnabled)
                    .labelsHidden()
                    .toggleStyle(OverviewSwitchStyle(title:title,activeColor:BuddyPalette.scenario))
                    .accessibilityIdentifier("usage-forecast-extra-enabled")
            }
            UsageForecastDateControl(selection:Binding(get:{state.extraResetDate},set:{state.selectExtraResetDate($0)}),
                                     minimum:state.now, maximum:state.maximumExtraResetDate, enabled:state.extraResetEnabled)
                .frame(height:layout.short ? 36 : 44).buddyField()
            if let announced = state.announcedReset {
                let applied = state.extraResetEnabled && state.extraResetDate == announced.date
                Button { state.useAnnouncedReset() } label: {
                    Label(applied
                          ? (announced.isApproximate ? L("已用公告时间（约）", "Announced time (approx.)") : L("已用公告时间", "Using announced time"))
                          : L("用下次全球重置", "Use next global reset"),
                          systemImage:applied ? "checkmark" : "arrow.triangle.2.circlepath")
                }.buttonStyle(.plain).foregroundStyle(BuddyPalette.accent)
                    .accessibilityIdentifier("usage-forecast-use-announced-reset")
                    .help(L("下次全球重置 · \(UsageForecastFormat.date(announced.date))", "Next global reset · \(UsageForecastFormat.date(announced.date))"))
            }
            if state.simulated && (!state.relevantScenario || state.waitingForUpdate) {
                Text(state.extraDetail).font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }
        .padding(.vertical,layout.short ? 8 : compact ? 14 : 18)
        .accessibilityHint(state.extraDetail)
    }

    private func pace(_ title: String, value: Double?, color: Color, compact: Bool) -> some View {
        HStack(alignment:.firstTextBaseline,spacing:8) {
            Text(title).font(.system(size:compact ? 14 : 16,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength:2)
            Text(UsageForecastFormat.rate(value))
                .font(.system(size:compact ? 25 : 32,weight:.bold)).monospacedDigit()
                .foregroundStyle(value == nil ? BuddyPalette.muted : color)
                .lineLimit(1).minimumScaleFactor(0.65)
            if value != nil { Text(L("/ 小时","/ hour")).font(.system(size:compact ? 14 : 16,weight:.medium)).fixedSize() }
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
}

@MainActor private struct UsageForecastHistoryPopover:View {
    let title:String
    let rows:[UsageForecastHistoryRow]
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text(title).font(.system(size:19,weight:.semibold)).accessibilityAddTraits(.isHeader)
            if rows.isEmpty {
                Text(L("暂无记录", "No records yet")).font(.system(size:14)).foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:80)
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:14) {
                        ForEach(rows) { row in
                            VStack(alignment:.leading,spacing:5) {
                                HStack {
                                    Text(row.title).font(.system(size:14,weight:.semibold))
                                    Spacer()
                                    if let date=row.date { Text(UsageForecastFormat.date(date)).font(.system(size:12)).foregroundStyle(.secondary) }
                                }
                                Text(row.detail).font(.system(size:13)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                                if let url=row.sourceURL { Link(L("查看来源", "View source"),destination:url).font(.system(size:12)) }
                            }
                            Divider()
                        }
                    }
                }.frame(maxHeight:350)
            }
        }.padding(22).frame(width:500)
    }
}

@MainActor private final class UsageForecastPlotHover:ObservableObject {
    @Published private(set) var date:Date?
    @Published private(set) var verticalFraction:CGFloat=0
    func set(date:Date,verticalFraction:CGFloat) {
        if self.date != date { self.date=date }
        if self.verticalFraction != verticalFraction { self.verticalFraction=verticalFraction }
    }
    func clear() { if date != nil { date=nil } }
}
private struct UsageForecastPlotAnchors:PreferenceKey {
    static var defaultValue:[String:Anchor<CGRect>]=[:]
    static func reduce(value:inout [String:Anchor<CGRect>],nextValue:()->[String:Anchor<CGRect>]) {
        value.merge(nextValue(),uniquingKeysWith:{ _,new in new })
    }
}

@MainActor private struct UsageForecastComparisonChart:View {
    @ObservedObject var state:UsageForecastPresentation
    let comparison:UsageForecastComparison
    let hover:UsageForecastPlotHover
    let short: Bool
    var body:some View {
        Chart {
            ForEach(Array(comparison.baselineWaitingIntervals.enumerated()),id:\.offset) { _,interval in
                RectangleMark(xStart:.value("Wait starts",interval.start),xEnd:.value("Wait ends",interval.end),
                    yStart:.value("Floor",0),yEnd:.value("Ceiling",100)).foregroundStyle(BuddyPalette.line.opacity(0.035))
                    .accessibilityLabel(L("等待时段", "Waiting"))
                    .accessibilityValue(UsageForecastFormat.time(interval.start)+" – "+UsageForecastFormat.time(interval.end))
            }
            paths(comparison.historySegments,color:BuddyPalette.history,dashed:false)
            if let handoff=comparison.historyHandoff {
                ForEach(handoff.points) {point in
                    LineMark(x:.value("Time",point.date),y:.value("Last known",point.remaining),series:.value("Segment",handoff.id))
                        .foregroundStyle(BuddyPalette.history).lineStyle(StrokeStyle(lineWidth:2,dash:[3,3])).interpolationMethod(.linear)
                        .accessibilityHidden(true)
                }
            }
            paths(comparison.baselineSegments,color:BuddyPalette.line,dashed:true)
            if state.extraResetEnabled { paths(visibleScenarioSegments,color:BuddyPalette.scenario,dashed:true) }
            if !state.waitingForUpdate,[UsageForecastState.ready,.learning,.quiet,.exhausted].contains(comparison.state),
               let remaining=state.window?.remainingPercent {
                RuleMark(x:.value("Now",state.now)).foregroundStyle(BuddyPalette.line.opacity(0.75)).lineStyle(StrokeStyle(lineWidth:1,dash:[3,3])).accessibilityHidden(true)
                PointMark(x:.value("Reading",comparison.baselineSegments.first?.points.first?.date ?? state.now),y:.value("Actual remaining",remaining))
                    .symbol { Circle().fill(BuddyPalette.line).overlay(Circle().stroke(Color.white,lineWidth:1.3)).frame(width:15,height:15) }
                    .annotation(position:.top,spacing:8) {
                        Text(UsageForecastFormat.percent(remaining,digits:0)).font(.system(size:15,weight:.semibold)).monospacedDigit()
                    }.accessibilityLabel(L("当前真实剩余", "Current actual remaining"))
            }
            if let first=comparison.historySegments.first?.points.first,state.now.timeIntervalSince(first.date) > max(60,comparison.domain.upperBound.timeIntervalSince(comparison.domain.lowerBound)*0.07) {
                PointMark(x:.value("Observed at",first.date),y:.value("Observed remaining",first.remaining))
                    .symbol { Circle().fill(BuddyPalette.history).overlay(Circle().stroke(Color.white,lineWidth:1)).frame(width:8,height:8) }
                    .annotation(position:.top,alignment:.leading,spacing:8) {
                        Text(UsageForecastFormat.percent(first.remaining,digits:0)).font(.system(size:13,weight:.medium)).foregroundStyle(Color.secondary)
                    }
            }
            if let reset=comparison.regularResetDate,reset > state.now,comparison.domain.contains(reset),
               let remaining=comparison.sample(at:reset)?.baselineRemaining {
                PointMark(x:.value("Regular reset",reset),y:.value("Projected remaining",remaining))
                    .symbol { Circle().fill(BuddyPalette.line).overlay(Circle().stroke(Color.white,lineWidth:1.2)).frame(width:15,height:15) }
                    .annotation(position:.top,alignment:.trailing,spacing:8) {
                        Text(UsageForecastFormat.percent(remaining,digits:0))
                            .font(.system(size:13,weight:.semibold)).foregroundStyle(BuddyPalette.secondary)
                    }
                    .accessibilityHidden(true)
            }
        }.chartXScale(domain:comparison.domain).chartYScale(domain:0...100)
            .chartXAxis {
                AxisMarks(values:visibleAxisDates) { value in
                    AxisGridLine(stroke:StrokeStyle(lineWidth:0.7,dash:[3,3])).foregroundStyle(BuddyPalette.chartGrid)
                    AxisValueLabel(anchor:value.index == 0 ? .topLeading : value.index == visibleAxisDates.count-1 ? .topTrailing : .top,
                        collisionResolution:.disabled) {
                        if let date=value.as(Date.self) { Text(axisLabel(date)).font(.system(size:13)).foregroundStyle(BuddyPalette.secondary) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position:.leading,values:short ? [0,50,100] : [0,20,40,60,80,100]) { value in
                    AxisGridLine(stroke:StrokeStyle(lineWidth:0.7,dash:[3,3])).foregroundStyle(BuddyPalette.chartGrid)
                    AxisValueLabel {
                        if let percent=value.as(Int.self) { Text("\(percent)%").font(.system(size:14)).foregroundStyle(BuddyPalette.secondary).frame(width:43,alignment:.trailing) }
                    }
                }
            }
            .chartLegend(.hidden)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    let plot=geometry[proxy.plotAreaFrame]
                    ZStack {
                        Rectangle().fill(Color.clear).contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let point):
                                    guard plot.contains(point),let date:Date=proxy.value(atX:point.x-plot.minX) else { hover.clear();return }
                                    hover.set(date:date,verticalFraction:(point.y-plot.minY)/max(1,plot.height))
                                case .ended: hover.clear()
                                }
                            }
                        Color.clear.frame(width:plot.width,height:plot.height).position(x:plot.midX,y:plot.midY)
                            .anchorPreference(key:UsageForecastPlotAnchors.self,value:.bounds) { ["plot":$0] }
                            .allowsHitTesting(false)
                    }
                }
            }.accessibilityLabel(L("剩余额度的常规与额外重置对比", "Remaining quota with regular and extra-reset scenarios"))
            .accessibilityIdentifier("usage-forecast-comparison-plot").transaction { $0.animation=nil }
    }
    @ChartContentBuilder private func paths(_ segments:[UsageForecastCurveSegment],color:Color,dashed:Bool)->some ChartContent {
        ForEach(segments,id:\.id) { segment in
            renderedLine(segment,color:color,dashed:dashed)
            if !dashed,let point=segment.points.last {
                PointMark(x:.value("Time",point.date),y:.value("Observed remaining",point.remaining))
                    .foregroundStyle(color).symbolSize(12)
            }
            ForEach(dashed && segment.kind != .waiting ? segment.points : []) { point in
                if dashed && segment.kind != .waiting {
                    let keyPoint=segment.kind == .resetJump || (color == BuddyPalette.scenario && point.date == comparison.regularResetDate)
                    PointMark(x:.value("Time",point.date),y:.value("Remaining",point.remaining))
                        .symbol {
                            Circle().fill(color).overlay(Circle().stroke(keyPoint ? Color.white : Color.clear,lineWidth:1.2))
                                .frame(width:keyPoint ? 16 : 8,height:keyPoint ? 16 : 8)
                        }
                        .annotation(position:.top,spacing:7) {
                            if segment.kind == .resetJump {
                                Text(UsageForecastFormat.percent(point.remaining,digits:0))
                                    .font(.system(size:14,weight:.semibold)).foregroundStyle(BuddyPalette.scenario)
                                    .offset(x: point.remaining > 0 ? 0 : -22)
                            } else if (!short || point.date == comparison.regularResetDate)
                                && abs(point.date.timeIntervalSince(state.now)) > 60
                                && !(color == BuddyPalette.line && point.date == comparison.regularResetDate)
                                && !(color == BuddyPalette.line && comparison.scenarioRelevant && point.date == comparison.extraResetDate)
                                && !(color == BuddyPalette.scenario && (segment.kind == .resetJump || segment.id == "scenario.before" || point.date == comparison.extraResetDate))
                                && (point.date == comparison.domain.upperBound || comparison.domain.upperBound.timeIntervalSince(point.date) >= comparison.domain.upperBound.timeIntervalSince(comparison.domain.lowerBound)*0.07) {
                                Text(UsageForecastFormat.percent(point.remaining,digits:0)).font(.system(size:13,weight:.medium)).monospacedDigit()
                                    .foregroundStyle(BuddyPalette.secondary)
                            }
                        }
                }
            }
        }
    }
    private func renderedLine(_ segment:UsageForecastCurveSegment,color:Color,dashed:Bool)->AnyChartContent {
        if #available(macOS 15.0,*) {return AnyChartContent(UsageForecastBatchedLine(segment:segment,color:color,dashed:dashed))}
        return AnyChartContent(UsageForecastLegacyLine(segment:segment,color:color,dashed:dashed))
    }
    private var visibleScenarioSegments:[UsageForecastCurveSegment] {
        comparison.scenarioSegments
    }
    private var visibleAxisDates:[Date] {
        let dates=comparison.axisDates
        guard let first=dates.first,let last=dates.last,first < last else {return dates}
        let step=max(1,Int(ceil(Double(dates.count-1)/4)))
        let spacing=last.timeIntervalSince(first)*0.10
        var result=[first]
        for index in stride(from:step,to:dates.count-1,by:step) {
            let date=dates[index]
            if date.timeIntervalSince(result.last!) >= spacing && last.timeIntervalSince(date) >= spacing {result.append(date)}
        }
        result.append(last)
        return result
    }
    private func axisLabel(_ date:Date)->String {
        if comparison.domain.upperBound.timeIntervalSince(comparison.domain.lowerBound) >= 2*86400 {return UsageForecastFormat.day(date)}
        let index=comparison.axisDates.firstIndex(of:date) ?? 0
        if index == 0 || !UsageTrendsPresentation.calendar.isDate(date,inSameDayAs:comparison.axisDates[max(0,index-1)]) {
            return UsageForecastFormat.day(date) + "\n" + UsageForecastFormat.time(date)
        }
        return UsageForecastFormat.time(date)
    }

}

@MainActor private struct UsageForecastHoverOverlay:View {
    @ObservedObject var hover:UsageForecastPlotHover
    let comparison:UsageForecastComparison?
    let anchor:Anchor<CGRect>?
    var body:some View {
        GeometryReader { geometry in
            if let date=hover.date,let comparison,let sample=comparison.sample(at:date),let anchor {
                let plot=geometry[anchor]
                let fraction=sample.date.timeIntervalSince(comparison.domain.lowerBound)/max(1,comparison.domain.upperBound.timeIntervalSince(comparison.domain.lowerBound))
                let origin=CGPoint(x:plot.minX+plot.width*fraction,y:plot.minY+plot.height*hover.verticalFraction)
                let count=[sample.observedRemaining,sample.carriedRemaining,sample.baselineRemaining,sample.scenarioRemaining].compactMap { $0 }.count
                let waiting = comparison.baselineWaitingIntervals.first { $0.start <= date && date < $0.end }
                let frame=UsageTrendTooltipPlacement.frame(anchor:CGRect(x:origin.x,y:origin.y,width:1,height:1),
                    size:CGSize(width:226,height:CGFloat(38+count*22+(waiting == nil ? 0 : 22))),bounds:CGRect(origin:.zero,size:geometry.size))
                VStack(alignment:.leading,spacing:5) {
                    Text(UsageForecastFormat.date(sample.date)).font(.system(size:12,weight:.medium))
                    if let value=sample.observedRemaining { row(L("实际观察", "Observed"),value:value,color:.primary) }
                    if let value=sample.carriedRemaining {row(L("最近观测", "Last observed"),value:value,color:.secondary)}
                    if let value=sample.baselineRemaining { row(L("常规", "Regular"),value:value,color:BuddyPalette.line) }
                    if let value=sample.scenarioRemaining { row(L("重置规划（模拟）", "Reset plan (scenario)"),value:value,color:BuddyPalette.scenario) }
                    if let waiting {
                        Text(L("等待常规重置至 ", "Waiting until ") + UsageForecastFormat.date(waiting.end))
                            .font(.system(size:12)).foregroundStyle(BuddyPalette.secondary)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }.padding(12).frame(width:frame.width,height:frame.height,alignment:.leading)
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:8))
                    .overlay(RoundedRectangle(cornerRadius:8).stroke(Color.primary.opacity(0.14),lineWidth:0.6))
                    .shadow(color:.black.opacity(0.16),radius:5,y:2).position(x:frame.midX,y:frame.midY)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func row(_ title:String,value:Double,color:Color)->some View {
        HStack { Text(title);Spacer(minLength:8);Text(UsageForecastFormat.percent(value)).monospacedDigit() }
            .font(.system(size:12)).foregroundStyle(color)
    }
}

@MainActor private struct UsageForecastWindowMenu: View {
    @ObservedObject var state: UsageForecastPresentation

    var body: some View {
        let title = state.window.map(state.windowLabel) ?? L("额度","Quota")
        Menu {
            ForEach(state.snapshot.windows) { window in
                Button { state.selectWindow(window.id) } label: {
                    if window.id == state.window?.id {
                        Label(state.windowLabel(window),systemImage:"checkmark")
                    } else { Text(state.windowLabel(window)) }
                }
            }
        } label: {
            HStack(spacing:8) {
                Text(title).font(.system(size:19,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.78)
                Image(systemName:"chevron.down").font(.system(size:12,weight:.semibold)).accessibilityHidden(true)
            }.frame(minHeight:34).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .foregroundStyle(BuddyPalette.ink)
        .disabled(state.snapshot.windows.isEmpty)
        .accessibilityLabel(L("预测额度","Forecast window"))
        .accessibilityValue(title).accessibilityIdentifier("usage-forecast-window")
    }
}

@MainActor private struct UsageForecastDateControl:View {
    @Binding var selection:Date
    let minimum:Date
    let maximum:Date
    let enabled:Bool
    @State private var showingCalendar=false
    var body:some View {
        HStack(alignment:.center,spacing:0) {
            Image(systemName:"calendar").font(.system(size:15,weight:.medium))
                .foregroundStyle(BuddyPalette.secondary).frame(width:28).accessibilityHidden(true)
            UsageForecastNativeDatePicker(selection:$selection,minimum:minimum,maximum:maximum,enabled:enabled)
                .frame(maxWidth:.infinity)
            Button { showingCalendar.toggle() } label: {
                Image(systemName:"chevron.down").font(.system(size:11,weight:.medium)).foregroundStyle(.secondary)
                    .frame(width:24,height:34).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(!enabled)
                .accessibilityLabel(L("选择模拟重置日期", "Choose simulated reset date"))
                .accessibilityIdentifier("usage-forecast-extra-calendar")
                .popover(isPresented:$showingCalendar,arrowEdge:.bottom) {
                    UsageForecastNativeCalendar(selection:$selection,minimum:minimum,maximum:maximum) { showingCalendar=false }
                        .fixedSize().padding(12)
                }
        }.padding(.horizontal,5)
            .onChange(of:enabled) { value in if !value { showingCalendar=false } }
            .onDisappear { showingCalendar=false }
    }
}

@MainActor private struct UsageForecastNativeCalendar:NSViewRepresentable {
    @Binding var selection:Date
    let minimum:Date
    let maximum:Date
    let onChoose:()->Void
    @Environment(\.colorScheme) private var scheme
    func makeCoordinator()->Coordinator { Coordinator(self) }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSDatePicker,context:Context)->CGSize? {
        nsView.intrinsicContentSize
    }
    func makeNSView(context:Context)->NSDatePicker {
        let picker=NSDatePicker(frame:.zero)
        picker.datePickerStyle = .clockAndCalendar;picker.datePickerMode = .single;picker.datePickerElements = .yearMonthDay
        picker.target=context.coordinator;picker.action=#selector(Coordinator.choose(_:))
        picker.setAccessibilityLabel(L("模拟重置日期", "Simulated reset date"))
        picker.setAccessibilityIdentifier("usage-forecast-extra-calendar-picker")
        return picker
    }
    func updateNSView(_ picker:NSDatePicker,context:Context) {
        context.coordinator.parent=self
        picker.appearance=NSAppearance(named:scheme == .dark ? .darkAqua : .aqua)
        let calendar=Calendar.autoupdatingCurrent
        picker.locale=AppLanguage.chinese ? Locale(identifier:"zh_CN") : .autoupdatingCurrent
        picker.minDate=calendar.startOfDay(for:minimum)
        let lastDay=calendar.startOfDay(for:maximum)
        picker.maxDate=calendar.date(byAdding:.day,value:1,to:lastDay)?.addingTimeInterval(-1) ?? maximum
        if picker.dateValue != selection { picker.dateValue=selection }
    }
    @MainActor final class Coordinator:NSObject {
        var parent:UsageForecastNativeCalendar
        init(_ parent:UsageForecastNativeCalendar) { self.parent=parent }
        @objc func choose(_ picker:NSDatePicker) {
            let calendar=Calendar.autoupdatingCurrent
            let time=calendar.dateComponents([.hour,.minute,.second],from:parent.selection)
            guard let selected=calendar.date(bySettingHour:time.hour ?? 0,minute:time.minute ?? 0,second:time.second ?? 0,
                of:picker.dateValue,matchingPolicy:.nextTime,repeatedTimePolicy:.first,direction:.forward) else { return }
            parent.selection=min(max(selected,parent.minimum),parent.maximum)
            parent.onChoose()
        }
    }
}

@MainActor private struct UsageForecastNativeDatePicker:NSViewRepresentable {
    @Binding var selection:Date
    let minimum:Date
    let maximum:Date
    let enabled:Bool
    @Environment(\.colorScheme) private var scheme
    func makeCoordinator()->Coordinator { Coordinator(self) }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSDatePicker,context:Context)->CGSize? {
        let intrinsic = nsView.intrinsicContentSize
        return CGSize(width:proposal.width ?? intrinsic.width,height:intrinsic.height)
    }
    func makeNSView(context:Context)->NSDatePicker {
        let picker=NSDatePicker(frame:.zero)
        picker.datePickerStyle = .textField;picker.datePickerMode = .single;picker.datePickerElements=[.yearMonthDay,.hourMinute]
        picker.presentsCalendarOverlay=true;picker.font = .systemFont(ofSize:14);picker.isBezeled=false;picker.drawsBackground=false
        picker.setContentHuggingPriority(.defaultLow,for:.horizontal)
        picker.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        picker.target=context.coordinator;picker.action=#selector(Coordinator.choose(_:))
        picker.setAccessibilityLabel(L("模拟重置时间", "Simulated reset time"));picker.setAccessibilityIdentifier("usage-forecast-extra-date")
        return picker
    }
    func updateNSView(_ picker:NSDatePicker,context:Context) {
        context.coordinator.parent=self
        picker.isEnabled=enabled;picker.appearance=NSAppearance(named:scheme == .dark ? .darkAqua : .aqua)
        let locale=AppLanguage.chinese ? Locale(identifier:"zh_CN") : Locale.autoupdatingCurrent
        if picker.locale != locale { picker.locale=locale }
        picker.minDate=minimum;picker.maxDate=maximum
        if picker.dateValue != selection { picker.dateValue=selection }
        picker.textColor = .labelColor;picker.backgroundColor=scheme == .dark ? NSColor(calibratedWhite:0.14,alpha:1) : .textBackgroundColor
    }
    @MainActor final class Coordinator:NSObject {
        var parent:UsageForecastNativeDatePicker
        init(_ parent:UsageForecastNativeDatePicker) { self.parent=parent }
        @objc func choose(_ picker:NSDatePicker) { parent.selection=picker.dateValue }
    }
}

@available(macOS 15.0,*)
@MainActor private struct UsageForecastBatchedLine:ChartContent {
    let segment:UsageForecastCurveSegment
    let color:Color
    let dashed:Bool
    @ChartContentBuilder var body:some ChartContent {
        LinePlot(segment.renderPoints,x:.value("Time",\.date),y:.value("Remaining",\.remaining),series:.value("Segment",\.series))
            .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth:2,dash:dashed ? [7,5] : []))
            .interpolationMethod(.linear)
    }
}
@MainActor private struct UsageForecastLegacyLine:ChartContent {
    let segment:UsageForecastCurveSegment
    let color:Color
    let dashed:Bool
    @ChartContentBuilder var body:some ChartContent {
        ForEach(segment.points) {point in
            LineMark(x:.value("Time",point.date),y:.value("Remaining",point.remaining),series:.value("Segment",segment.id))
                .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth:2,dash:dashed ? [7,5] : []))
                .interpolationMethod(.linear)
        }
    }
}
