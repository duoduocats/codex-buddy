import AppKit
import SwiftUI
import Charts

// Only the cursor and floating overlays observe pointer/focus changes;
// statistics and calendar projections stay unchanged.
@MainActor final class UsageTrendInteraction: ObservableObject {
    @Published private(set) var hoveredDay: String?
    @Published private(set) var focusedDay: String?
    var activeDay: String? { hoveredDay ?? focusedDay }
    func hover(_ day: String,active: Bool) {
        if active { if hoveredDay != day { hoveredDay=day } }
        else if hoveredDay == day { hoveredDay=nil }
    }
    func focus(_ day: String,active: Bool) {
        if active { if focusedDay != day { focusedDay=day } }
        else if focusedDay == day { focusedDay=nil }
    }
    func clear() {
        if hoveredDay != nil { hoveredDay=nil }
        if focusedDay != nil { focusedDay=nil }
    }
}

enum UsageTrendTooltipPlacement {
    static func frame(anchor: CGRect,size: CGSize,bounds: CGRect,margin: CGFloat = 8,gap: CGFloat = 8) -> CGRect {
        let inset=bounds.insetBy(dx:margin,dy:margin)
        let width=min(size.width,max(0,inset.width)),height=min(size.height,max(0,inset.height))
        let x=min(max(inset.minX,anchor.midX-width/2),max(inset.minX,inset.maxX-width))
        let above=anchor.minY-gap-height
        let proposedY=above >= inset.minY ? above : anchor.maxY+gap
        let y=min(max(inset.minY,proposedY),max(inset.minY,inset.maxY-height))
        return CGRect(x:x,y:y,width:width,height:height)
    }
}

private struct UsageTrendCellAnchors: PreferenceKey {
    static var defaultValue: [String:Anchor<CGRect>] = [:]
    static func reduce(value: inout [String:Anchor<CGRect>],nextValue: () -> [String:Anchor<CGRect>]) {
        value.merge(nextValue(),uniquingKeysWith:{ _,new in new })
    }
}

@MainActor struct UsageTrendsPage: View {
    @ObservedObject var state: UsageTrendsPresentation
    @State private var interaction = UsageTrendInteraction()
    private let framesChanged: (([String:CGRect]) -> Void)?
    init(state: UsageTrendsPresentation,interaction: UsageTrendInteraction? = nil,framesChanged: (([String:CGRect]) -> Void)? = nil) {
        self.state=state;self.framesChanged=framesChanged
        _interaction=State(initialValue:interaction ?? UsageTrendInteraction())
    }
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment:.leading,spacing:BuddyLayout.sectionGap) {
                    summary
                    if let error=state.error {
                        HStack(spacing:10) {
                            Image(systemName:"exclamationmark.circle").accessibilityHidden(true)
                            Text(error).fixedSize(horizontal:false,vertical:true)
                            Spacer(minLength:12)
                            Button(L("重试", "Retry")) { state.refresh() }.buttonStyle(.link).disabled(state.refreshing)
                        }.font(.system(size:12)).foregroundStyle(.secondary).padding(.top,16)
                    }
                    if state.statistics?.daily != nil {
                        UsageTrendCalendar(state:state,interaction:interaction,width:gridWidth(geometry.size))
                            .padding(20).buddySurface()
                        UsageTrendFullChart(state:state,interaction:interaction,plotHeight:chartHeight(in:geometry.size))
                            .padding(20).buddySurface()
                    } else {
                        emptyState.frame(maxWidth:.infinity,minHeight:320).buddySurface()
                    }
                }.padding(.horizontal,BuddyLayout.pageInset).padding(.top,4).padding(.bottom,12)
                    .frame(maxWidth:.infinity,alignment:.leading)
            }.overlayPreferenceValue(UsageTrendCellAnchors.self) { anchors in
                UsageTrendTooltipOverlay(interaction:interaction,map:state.calendarData,index:state.calendarIndex,anchors:anchors,framesChanged:framesChanged)
            }.onDisappear { interaction.clear() }
                .onChange(of:state.calendarRevision) { _ in
                    if let day=interaction.activeDay, state.calendarIndex[day] == nil { interaction.clear() }
                }
        }.background(BuddyPalette.canvas)
    }
    private func gridWidth(_ size: CGSize) -> CGFloat {
        max(1, size.width - 2 * (BuddyLayout.pageInset + 20))
    }

    private func chartHeight(in size: CGSize) -> CGFloat {
        let grid = UsageTrendGridGeometry.fitting(columns: state.calendarData.columns.count, width: gridWidth(size))
        // Summary, calendar chrome, section insets and chart controls.
        return max(212, size.height - grid.size.height - 394)
    }

    private var summary: some View {
        HStack(spacing: 0) {
            metric(L("累计 Token 数", "Lifetime tokens"), value: UsageTrendFormat.tokens(state.statistics?.lifetimeTokens),
                   symbol: "square.stack.3d.up", prominent: true)
            metric(L("Token 使用峰值", "Peak daily tokens"), value: UsageTrendFormat.tokens(state.statistics?.peakDailyTokens),
                   symbol: "chart.bar.fill")
            Divider().frame(height: 48)
            metric(L("最长任务用时", "Longest task"), value: UsageTrendFormat.duration(state.statistics?.longestRunningTurnSec),
                   symbol: "clock")
            Divider().frame(height: 48)
            metric(L("最长连续天数", "Longest streak"), value: StatisticsFormat.days(state.statistics?.longestStreakDays),
                   symbol: "flame")
            Divider().frame(height: 48)
            metric(L("当前连续天数", "Current streak"), value: StatisticsFormat.days(state.statistics?.currentStreakDays),
                   symbol: "calendar")
        }.frame(height: 100).buddySurface()
    }

    private func metric(_ label: String, value: String, symbol: String, prominent: Bool = false) -> some View {
        VStack(spacing: 9) {
            Text(value).font(BuddyLayout.number).lineLimit(1).minimumScaleFactor(0.58)
                .foregroundStyle(prominent ? Color.white : BuddyPalette.ink)
            Label(label, systemImage: symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(prominent ? Color.white : BuddyPalette.secondary)
                .lineLimit(1).minimumScaleFactor(0.78)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(prominent ? BuddyPalette.highlight : .clear,
                    in: RoundedRectangle(cornerRadius: BuddyLayout.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        VStack(spacing:14) {
            if state.refreshing { ProgressView() }
            else { Image(systemName:"chart.bar.xaxis").font(.system(size:28,weight:.light)).foregroundStyle(.secondary).accessibilityHidden(true) }
            Text(state.refreshing ? L("正在读取用量…", "Loading usage…") : emptyTitle).font(.system(size:15,weight:.medium))
            Button(L("刷新", "Refresh")) { state.refresh() }.buttonStyle(.bordered).disabled(state.refreshing)
        }.padding(24)
    }
    private var emptyTitle: String {
        state.statistics?.daily == nil ? L("暂时无法读取用量", "Usage is unavailable") : L("还没有用量记录", "No usage recorded yet")
    }
}

private struct UsageTrendRangeMenu: View {
    @Binding var selection: UsageTrendRange

    var body: some View {
        BuddyChoiceMenu(choices: [
            .init(id: UsageTrendRange.days30.rawValue, title: L("近30天", "Last 30 days"), caption: L("近30天", "30 days")),
            .init(id: UsageTrendRange.days90.rawValue, title: L("近90天", "Last 90 days"), caption: L("近90天", "90 days")),
            .init(id: UsageTrendRange.year.rawValue, title: L("一年", "One year"))
        ], selectedID: selection.rawValue, label: L("曲线范围", "Chart range"), identifier: "usage-trends-range") { id in
            if let range = UsageTrendRange(rawValue: id) { selection = range }
        }.frame(width: 108, height: 34)
    }
}

@MainActor private struct UsageTrendCalendar: View {
    @ObservedObject var state: UsageTrendsPresentation
    let interaction: UsageTrendInteraction
    let width: CGFloat
    @Environment(\.colorScheme) private var scheme
    private var map: UsageTrendHeatmap { state.calendarData }
    private var grid: UsageTrendGridGeometry { .fitting(columns: map.columns.count, width: width) }
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack(spacing:22) {
                BuddySectionTitle(title:L("Token 活动", "Token activity"), symbol:"square.grid.3x3.fill")
                Spacer(minLength:12)
                Text(L("年度", "Year")).font(.system(size:13)).foregroundStyle(.secondary)
            }.frame(height:34)
            VStack(alignment:.leading,spacing:12) {
                UsageTrendCalendarSurface(map:map,geometry:grid,selectedDay:state.selectedDay,interaction:interaction,
                    dark:scheme == .dark,select:state.selectDate)
                    .frame(width:grid.size.width,height:grid.size.height)
                    .anchorPreference(key:UsageTrendCellAnchors.self,value:.bounds) {["grid":$0]}
                ZStack(alignment:.topLeading) {
                    ForEach(ticks) { tick in
                        Text(UsageTrendFormat.month(tick.date,year:false)).font(.system(size:12)).foregroundStyle(.secondary)
                            .offset(x:monthX(tick))
                    }
                }.frame(height:14)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private func monthWidth(_ tick: UsageTrendMonthTick) -> CGFloat {
        (UsageTrendFormat.month(tick.date,year:false) as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:12)]).width+2
    }
    private func monthX(_ tick: UsageTrendMonthTick) -> CGFloat {
        let gridWidth = grid.size.width
        return min(max(0,CGFloat(tick.column)*(grid.cell+grid.gap)),max(0,gridWidth-monthWidth(tick)))
    }
    private var ticks: [UsageTrendMonthTick] {
        var previousRight: CGFloat = -100
        let first=map.monthTicks.first
        let hidePartialFirst=UsageTrendsPresentation.calendar.component(.day,from:map.startDate) > 1 && map.monthTicks.count > 12
        return map.monthTicks.filter { tick in
            if hidePartialFirst && tick == first { return false }
            let x=monthX(tick)
            guard x-previousRight >= 6 else { return false }
            previousRight=x+monthWidth(tick);return true
        }
    }
}

@MainActor private struct UsageTrendFullChart: View {
    @ObservedObject var state: UsageTrendsPresentation
    @ObservedObject var interaction:UsageTrendInteraction
    let plotHeight:CGFloat
    @State private var hoveredPointID:String?
    private var activePoint:UsageTrendPoint? {
        if let id=hoveredPointID {return state.chartPoints.first {$0.id == id}}
        if let day=interaction.activeDay {return state.chartPoint(forDay:day)}
        return state.selected
    }
    private var showingTooltip:Bool {hoveredPointID != nil || interaction.activeDay != nil}
    private var pointLabel:String {
        guard let point=activePoint else {return ""}
        if state.grouping == .weekly {
            let crossYear=UsageTrendsPresentation.calendar.component(.year,from:point.startDate) != UsageTrendsPresentation.calendar.component(.year,from:point.endDate)
            return UsageTrendFormat.date(point.startDate,year:true)+" – "+UsageTrendFormat.date(point.endDate,year:crossYear)
        }
        return UsageTrendFormat.date(point.date,year:true)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(alignment:.center,spacing:14) {
                BuddySectionTitle(title:L("用量走势", "Usage trend"),symbol:"chart.xyaxis.line")
                HStack(spacing:3) {
                    ForEach(UsageTrendGrouping.allCases,id:\.self) {mode in
                        Button {state.grouping=mode} label:{
                            Text(mode == .daily ? L("日", "Day") : mode == .weekly ? L("周", "Week") : L("累计", "Total"))
                                .font(.system(size:12,weight:.medium)).frame(width:AppLanguage.chinese ? 43 : 50,height:28)
                                .background(state.grouping == mode ? BuddyPalette.raised : Color.clear,in:RoundedRectangle(cornerRadius:6))
                                .foregroundStyle(state.grouping == mode ? BuddyPalette.accent : BuddyPalette.secondary).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(state.grouping == mode ? .isSelected : [])
                            .accessibilityIdentifier("usage-trends-group-"+mode.rawValue)
                    }
                }.padding(3).background(BuddyPalette.inset,in:RoundedRectangle(cornerRadius:9))
                    .accessibilityElement(children:.contain).accessibilityLabel(L("曲线统计方式", "Chart aggregation"))
                Spacer(minLength:8)
                UsageTrendRangeMenu(selection:$state.range)
                Divider().frame(height:24)
                HStack(alignment:.firstTextBaseline,spacing:5) {
                    Text(state.periodTotalText).font(.system(size:22,weight:.semibold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.64)
                    Text("Token").font(.system(size:14,weight:.medium)).foregroundStyle(BuddyPalette.secondary)
                }.accessibilityElement(children:.combine)
            }.frame(height:34)
            if state.chartSegments.isEmpty {
                Text(L("这段时间暂无记录", "No records in this range")).font(.system(size:13)).foregroundStyle(.secondary)
                    .frame(maxWidth:.infinity,minHeight:228)
            } else {
                plot.frame(height:plotHeight).padding(.top,8)
            }
        }
    }
    private var plot: some View {
        Chart {
            if state.grouping == .weekly,let point=activePoint {
                RectangleMark(xStart:.value("Week begins",point.startDate),xEnd:.value("Week ends",min(xDomain.upperBound,UsageTrendsPresentation.calendar.date(byAdding:.day,value:1,to:point.endDate) ?? point.endDate)),
                    yStart:.value("Floor",0),yEnd:.value("Ceiling",state.chartYMaximum))
                    .foregroundStyle(BuddyPalette.line.opacity(0.045)).accessibilityHidden(true)
            }
            renderedSeries
            if let selected=activePoint {
                RuleMark(x:.value("Selected",selected.date)).foregroundStyle(BuddyPalette.line.opacity(0.8))
                    .lineStyle(StrokeStyle(lineWidth:1,dash:[4,3])).accessibilityHidden(true)
                if let tokens=selected.tokens {
                PointMark(x:.value("Selected",selected.date),y:.value("Selected tokens",Double(tokens)))
                    .symbol {
                        Circle().fill(BuddyPalette.line).overlay(Circle().stroke(Color.white,lineWidth:1.3)).frame(width:16,height:16)
                    }
                    .annotation(position:.top,alignment:annotationAlignment,spacing:8) {
                        if !showingTooltip {Text(UsageTrendFormat.value(selected)).font(.system(size:13,weight:.medium)).monospacedDigit().fixedSize()}
                    }.accessibilityHidden(true)
                }
            }
        }.chartXScale(domain:xDomain).chartYScale(domain:0...state.chartYMaximum)
            .chartXAxis {
                AxisMarks(values:axisDates) { value in
                    AxisGridLine(stroke:StrokeStyle(lineWidth:0.6,dash:[3,3])).foregroundStyle(Color.primary.opacity(0.085))
                    AxisValueLabel(anchor:.top,collisionResolution:.disabled) {
                        if let date=value.as(Date.self) { Text(UsageTrendFormat.date(date)).font(.system(size:12)) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position:.leading,values:state.chartYTicks) { value in
                    AxisGridLine(stroke:StrokeStyle(lineWidth:0.6,dash:[3,3])).foregroundStyle(BuddyPalette.chartGrid)
                    AxisValueLabel {
                        if let tokens=value.as(Double.self) {
                            Text(UsageTrendFormat.chartTokens(tokens)).font(.system(size:12)).frame(width:54,alignment:.trailing)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    ZStack(alignment:.topLeading) {
                    Rectangle().fill(Color.clear).contentShape(Rectangle())
                        .onContinuousHover {phase in
                            switch phase {
                            case .active(let location):
                                let bounds=geometry[proxy.plotAreaFrame]
                                guard location.x >= bounds.minX,location.x <= bounds.maxX,
                                      let date:Date=proxy.value(atX:location.x-bounds.minX) else {hoveredPointID=nil;return}
                                let nearest=state.chartPoints.min {abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))}
                                if hoveredPointID != nearest?.id {hoveredPointID=nearest?.id}
                            case .ended:hoveredPointID=nil
                            }
                        }
                        .gesture(DragGesture(minimumDistance:0).onChanged { value in
                            let bounds=geometry[proxy.plotAreaFrame]
                            guard bounds.contains(value.location),let date: Date=proxy.value(atX:value.location.x-bounds.minX) else { return }
                            state.selectNearestChartDate(date)
                        })
                    if showingTooltip,let point=activePoint,let x=proxy.position(forX:point.date) {
                        let bounds=geometry[proxy.plotAreaFrame]
                        let width:CGFloat=min(220,bounds.width)
                        VStack(alignment:.leading,spacing:3) {
                            Text(pointLabel).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
                            Text(point.tokens.map {(point.isPartialPeriod ? "≥ " : "")+UsageTrendFormat.exactTokens($0)+" Token"} ?? L("暂无记录", "No record")).font(.system(size:13,weight:.medium)).monospacedDigit()
                        }.padding(9).frame(width:width,alignment:.leading).background(BuddyPalette.raised,in:RoundedRectangle(cornerRadius:9))
                            .overlay(RoundedRectangle(cornerRadius:8).stroke(Color.primary.opacity(0.12),lineWidth:0.7))
                            .position(x:min(max(bounds.minX+width/2,bounds.minX+x),bounds.maxX-width/2),y:bounds.minY+27)
                            .allowsHitTesting(false)
                    }
                    }
                }
            }
            .onChange(of:state.grouping) {_ in hoveredPointID=nil}
            .onChange(of:state.range) {_ in hoveredPointID=nil}
            .onDisappear {hoveredPointID=nil}
            .accessibilityIdentifier("usage-trends-plot")
            .accessibilityAction(named:L("上一条记录", "Previous record")) { selectAdjacent(-1) }
            .accessibilityAction(named:L("下一条记录", "Next record")) { selectAdjacent(1) }
    }
    private var renderedSeries:AnyChartContent {
        if #available(macOS 15.0,*) {return AnyChartContent(UsageTrendBatchedSeries(segments:state.renderSegments))}
        return AnyChartContent(legacySeries)
    }
    @ChartContentBuilder private var legacySeries:some ChartContent {
                ForEach(state.chartSegments,id:\.id) { segment in
                    ForEach(segment.points) { point in
                        AreaMark(x:.value("Date",point.date),y:.value("Tokens",Double(point.tokens ?? 0)),series:.value("Segment",segment.id))
                            .foregroundStyle(LinearGradient(colors:[BuddyPalette.line.opacity(0.22),BuddyPalette.line.opacity(0.015)],startPoint:.top,endPoint:.bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x:.value("Date",point.date),y:.value("Tokens",Double(point.tokens ?? 0)),series:.value("Segment",segment.id))
                            .foregroundStyle(BuddyPalette.line).lineStyle(StrokeStyle(lineWidth:2)).interpolationMethod(.monotone)
                        PointMark(x:.value("Date",point.date),y:.value("Tokens",Double(point.tokens ?? 0)))
                            .foregroundStyle(BuddyPalette.line).symbolSize(28)
                            .accessibilityLabel(UsageTrendFormat.title(point,grouping:state.grouping))
                            .accessibilityValue(point.tokens.map { (point.isPartialPeriod ? "≥ " : "")+UsageTrendFormat.exactTokens($0)+" Token" } ?? "— Token")
                    }
                }
    }
    private var xDomain: ClosedRange<Date> {
        let start=state.data.rangeStartDate
        let end=state.data.rangeEndDate
        return start...(end > start ? end : UsageTrendsPresentation.calendar.date(byAdding:.day,value:1,to:start) ?? start.addingTimeInterval(86_400))
    }
    private var axisDates: [Date] {
        let all=state.chartPoints
        guard let first=all.firstIndex(where:{ $0.tokens != nil }),let last=all.lastIndex(where:{ $0.tokens != nil }) else { return [] }
        let points=Array(all[first...last])
        let step=max(1,Int(ceil(Double(points.count-1)/10)))
        var indexes=Array(stride(from:0,to:points.count,by:step))
        let lastIndex=points.count-1
        if indexes.last != lastIndex {
            if let prior=indexes.last,lastIndex-prior < step { indexes.removeLast() }
            indexes.append(lastIndex)
        }
        return indexes.map { points[$0].date }
    }
    private var annotationAlignment: Alignment {
        guard let selected=activePoint else { return .center }
        let duration=xDomain.upperBound.timeIntervalSince(xDomain.lowerBound)
        guard duration > 0 else { return .center }
        let fraction=selected.date.timeIntervalSince(xDomain.lowerBound)/duration
        return fraction < 0.18 ? .leading : fraction > 0.82 ? .trailing : .center
    }
    private func selectAdjacent(_ offset: Int) {
        let records=state.listPoints
        guard !records.isEmpty else { return }
        let index=records.firstIndex(where:{ $0.id == state.selectedID }) ?? records.count-1
        state.select(records[min(max(0,index+offset),records.count-1)])
    }
}

@MainActor private struct UsageTrendTooltipOverlay: View {
    @ObservedObject var interaction: UsageTrendInteraction
    let map: UsageTrendHeatmap
    let index: UsageCalendarIndex
    let anchors: [String:Anchor<CGRect>]
    let framesChanged: (([String:CGRect]) -> Void)?
    var body: some View {
        GeometryReader { proxy in
            let gridFrame=anchors["grid"].map {proxy[$0]} ?? .zero
            let grid = UsageTrendGridGeometry.fitting(columns:map.columns.count, width:gridFrame.width)
            if let framesChanged {
                let frames = grid.frames(in:map,origin:gridFrame.origin)
                Color.clear.onAppear { framesChanged(frames) }.onChange(of:frames) { framesChanged($0) }
            }
            if let day = interaction.activeDay, let entry = index[day] {
                let anchor = grid.rect(column:entry.column, row:entry.row)
                    .offsetBy(dx:gridFrame.minX,dy:gridFrame.minY)
                let cell = entry.cell
                if anchor.intersects(CGRect(origin:.zero,size:proxy.size)) {
                    let tokenText=UsageTrendFormat.exactTokens(cell.tokens ?? 0)+" Token"
                    let dateText=UsageTrendFormat.date(cell.date,year:true)
                    let textWidth=(tokenText as NSString).size(withAttributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:13,weight:.regular)]).width
                    let dateWidth=(dateText as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:13)]).width
                    let bounds=CGRect(origin:.zero,size:proxy.size)
                    let frame=UsageTrendTooltipPlacement.frame(anchor:anchor,size:CGSize(width:max(140,min(300,max(textWidth,dateWidth)+24)),height:54),bounds:bounds)
                    VStack(alignment:.leading,spacing:4) {
                        Text(dateText)
                        Text(tokenText).monospacedDigit()
                    }.font(.system(size:13)).lineLimit(1).minimumScaleFactor(0.85)
                        .frame(width:max(0,frame.width-24),height:max(0,frame.height-16),alignment:.leading).padding(.horizontal,12).padding(.vertical,8)
                        .background(BuddyPalette.raised,in:RoundedRectangle(cornerRadius:9))
                        .overlay(RoundedRectangle(cornerRadius:8).stroke(Color.primary.opacity(0.12),lineWidth:0.6))
                        .shadow(color:.black.opacity(0.18),radius:6,y:3)
                        .position(x:frame.midX,y:frame.midY)
                    let above=frame.maxY <= anchor.minY
                    Image(systemName:above ? "arrowtriangle.down.fill" : "arrowtriangle.up.fill")
                        .font(.system(size:9)).foregroundStyle(BuddyPalette.raised)
                        .position(x:min(max(anchor.midX,frame.minX+12),frame.maxX-12),y:above ? frame.maxY+2 : frame.minY-2)
                        .accessibilityHidden(true)
                }
            }
        }.allowsHitTesting(false)
    }
}

@available(macOS 15.0,*)
@MainActor private struct UsageTrendBatchedSeries:ChartContent {
    let segments:[UsageTrendRenderSegment]
    @ChartContentBuilder var body:some ChartContent {
                ForEach(segments) { segment in
                    AreaPlot(segment.points,x:.value("Date",\.date),y:.value("Tokens",\.tokens),series:.value("Segment",\.series))
                        .foregroundStyle(LinearGradient(colors:[BuddyPalette.line.opacity(0.22),BuddyPalette.line.opacity(0.015)],startPoint:.top,endPoint:.bottom))
                        .interpolationMethod(.monotone)
                    LinePlot(segment.points,x:.value("Date",\.date),y:.value("Tokens",\.tokens),series:.value("Segment",\.series))
                        .foregroundStyle(BuddyPalette.line).lineStyle(StrokeStyle(lineWidth:2)).interpolationMethod(.monotone)
                    PointPlot(segment.points,x:.value("Date",\.date),y:.value("Tokens",\.tokens))
                        .foregroundStyle(BuddyPalette.line).symbolSize(28)
                }
    }
}
