import SwiftUI

private extension ResetCalendarKind {
    var symbol: String { self == .bankedReset ? "ticket" : "arrow.triangle.2.circlepath" }
    var name: String { self == .bankedReset ? L("重置券","Reset credit") : L("额度重置","Quota reset") }
    var action: String { self == .bankedReset ? L("发放重置券","Reset credit grant") : name }
    var ink: Color { self == .bankedReset ? BuddyPalette.accent : BuddyPalette.scenario }
    var paper: Color { self == .bankedReset ? BuddyPalette.highlight : Color(red:0.63,green:0.29,blue:0.035) }
}

private extension ResetCalendarEvent {
    var actionTitle: String { explicitlyGlobal ? L("全球额度重置","Global quota reset") : kind.action }
    func timeText(_ labels:CalendarLabels) -> String? {
        guard let date=clockTime else { return nil }
        let clock=labels.clock(date)
        return estimatedTime != nil ? L("\(clock) 左右","Around \(clock)") : clock
    }
}

private extension ResetTimestampBasis {
    var placementLabel: String {
        self == .collected ? L("按收录日展示", "Shown on date collected") : L("按公告日展示", "Shown on announcement date")
    }
}

private struct CalendarLabels {
    let calendar: Calendar
    var style: Date.FormatStyle {
        Date.FormatStyle(locale: AppLanguage.chinese ? Locale(identifier:"zh_CN") : .autoupdatingCurrent,
                         calendar: calendar, timeZone: calendar.timeZone)
    }
    func day(_ date: Date) -> String { date.formatted(style.month().day().weekday(.abbreviated)) }
    func month(_ date: Date) -> String { date.formatted(style.year().month(.wide)) }
    func clock(_ date: Date) -> String {
        String(format:"%02d:%02d",calendar.component(.hour,from:date),calendar.component(.minute,from:date))
    }
    func stamp(_ date: Date) -> String { date.formatted(style.year().month().day()) + "  " + clock(date) }
    var zone: String {
        if calendar.timeZone.identifier == "Asia/Shanghai", AppLanguage.chinese { return "北京时间" }
        return calendar.timeZone.localizedName(for:.generic,locale:style.locale) ?? calendar.timeZone.identifier
    }
}

struct ResetCalendarPage: View {
    @ObservedObject var manager: ResetReminderManager
    @ObservedObject var timeline: ResetTimeline
    let sample: Bool
    private var now: Date { timeline.snapshot.now }
    @Environment(\.timeZone) private var timeZone
    @State private var selectedDay: Date?
    @State private var selectedID: String?
    private var calendar: Calendar {
        var value=Calendar(identifier:.gregorian)
        value.timeZone=timeZone
        value.firstWeekday=2
        return value
    }
    private var labels: CalendarLabels { CalendarLabels(calendar:calendar) }

    var body: some View {
        let schedule = timeline.snapshot.schedule
        let automatic=schedule.next ?? schedule.pending.first ?? schedule.events.first
        let explicitEvent = selectedID.flatMap { id in schedule.events.first { $0.id == id } }
        let activeDay = explicitEvent?.displayDay(in:calendar, at:now)
            ?? selectedDay ?? automatic?.displayDay(in:calendar, at:now) ?? calendar.startOfDay(for:now)
        let first=calendar.dateInterval(of:.month,for:activeDay)!.start
        let dated=schedule.eventsByDay(in:calendar, at:now)
        let dayEvents=dated[calendar.startOfDay(for:activeDay)] ?? []
        let detail=explicitEvent ?? (selectedDay == nil ? automatic : dayEvents.first)
        let highlightedDay: Date? = (explicitEvent != nil || selectedDay == nil) ? detail?.displayDay(in:calendar, at:now) : activeDay
        GeometryReader { proxy in
            let contentWidth = max(0,proxy.size.width - 2 * BuddyLayout.pageInset)
            let wide = contentWidth >= 730
            let rowHeight = min(104,max(64,(proxy.size.height-350)/6))
            let layout = wide ? AnyLayout(HStackLayout(alignment:.top,spacing:BuddyLayout.sectionGap)) :
                AnyLayout(VStackLayout(alignment:.leading,spacing:BuddyLayout.sectionGap))
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment:.leading,spacing:BuddyLayout.sectionGap) {
                        HStack {
                            BuddySectionTitle(title:L("重置日历","Reset calendar"),symbol:"calendar")
                            Spacer()
                            if sample { Text(L("模拟数据","Sample data"));Divider().frame(height:13) }
                            Label(labels.zone,systemImage:"globe.asia.australia").foregroundStyle(BuddyPalette.secondary)
                        }.font(BuddyLayout.caption).id("calendar-top")
                        if !manager.acceptsResetMessages {
                            BuddyEmptyState(symbol:"calendar",title:L("重置提醒已关闭","Reset reminders are off"),
                                            detail:L("可在「顶栏」中开启消息通知和重置提醒。","Enable messages and reset reminders in Menu Bar."))
                                .padding(.vertical,55)
                        } else {
                            summary(schedule)
                                .padding(.horizontal, 22).padding(.vertical, 16)
                                .frame(maxWidth: .infinity, alignment: .leading).buddySurface()
                            layout {
                                monthGrid(first,activeDay:highlightedDay,dated:dated,rowHeight:rowHeight)
                                    .padding(wide && contentWidth < 900 ? 14 : 22)
                                    .frame(width:wide ? (contentWidth-BuddyLayout.sectionGap)*0.58 : nil)
                                    .buddySurface()
                                VStack(alignment:.leading,spacing:14) {
                                    if dayEvents.count>1, let detail, dayEvents.contains(where:{$0.id==detail.id}) {
                                        Menu {
                                            ForEach(dayEvents) { event in
                                                Button(event.latest.title) { selectedID=event.id }
                                            }
                                        } label: { Label(L("当天记录（\(dayEvents.count)）","Records on this day (\(dayEvents.count))"),systemImage:"list.bullet") }
                                    }
                                    if let detail {
                                        if let basis = detail.historyDateBasis(at: now) {
                                            Text(basis.placementLabel)
                                                .font(.subheadline).foregroundStyle(.secondary)
                                        } else if detail.day(in:calendar) == nil {
                                            Text(L("时间待定","Date pending"))
                                                .font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        eventDetail(detail,large:contentWidth>=900)
                                    } else {
                                        Label(L("当天暂无重置安排","No resets scheduled for this day"),systemImage:"calendar")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(BuddyPalette.secondary)
                                            .frame(maxWidth:.infinity, minHeight: 178).buddySurface()
                                    }
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }
                            if !schedule.pending.isEmpty {
                                pendingList(events: schedule.pending, reader: reader).padding(20).buddySurface()
                            }
                        }
                    }.padding(BuddyLayout.pageInset).frame(maxWidth:.infinity,alignment:.leading)
                }
            }
        }
    }

    private func pendingList(events: [ResetCalendarEvent], reader: ScrollViewProxy) -> some View {
        VStack(alignment:.leading,spacing:10) {
            Text(L("时间待定","Date pending")).font(.headline)
            ForEach(events) { event in
                Button {
                    selectedDay=event.displayDay(in:calendar, at:now) ?? selectedDay
                    selectedID=event.id
                    reader.scrollTo("calendar-top",anchor:.top)
                } label: {
                    HStack(spacing:10) {
                        Image(systemName:event.kind.symbol).foregroundStyle(event.kind.ink)
                        Text(event.latest.title).multilineTextAlignment(.leading)
                        Spacer()
                        Text((event.latest.timestampBasis == .collected ? L("收录 ","Collected ") : L("公告 ","Published ")) + labels.stamp(event.latest.publishedAt))
                            .font(.caption).foregroundStyle(.secondary)
                        Image(systemName:"chevron.right").foregroundStyle(.secondary)
                    }.padding(.vertical,4).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private func summary(_ schedule: ResetCalendarSchedule) -> some View {
        VStack(alignment:.leading,spacing:6) {
            if let next=schedule.next {
                Button {
                    selectedDay=next.day(in:calendar);selectedID=next.id
                } label: {
                    HStack(spacing:16) {
                        Image(systemName: next.kind.symbol).font(.system(size: 23, weight: .medium))
                            .foregroundStyle(next.kind.ink).frame(width:48,height:48)
                            .background(next.kind.ink.opacity(0.10),in:RoundedRectangle(cornerRadius:13))
                            .accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:5) {
                            Text(L("下次安排","Next reset")).font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary)
                            Text(scheduleText(next)).font(.system(size:23,weight:.semibold,design:.rounded))
                                .monospacedDigit().fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer(minLength:8)
                        Text(next.actionTitle).font(.system(size:16,weight:.semibold))
                            .foregroundStyle(next.kind.ink)
                        Image(systemName:"arrow.up.right").font(.system(size:14,weight:.medium))
                            .foregroundStyle(BuddyPalette.secondary).accessibilityHidden(true)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else if let pending=schedule.pending.first {
                Label(pending.actionTitle+" · "+L("具体时间待定","Time to be announced"),systemImage:pending.kind.symbol)
                    .font(.system(size:21,weight:.semibold))
            } else {
                let text = !manager.hasResetDocument && manager.checking ? L("正在获取重置安排…","Loading reset schedule…") :
                    !manager.hasResetDocument && manager.resetFetchFailed ? L("暂时无法获取重置安排","Reset schedule unavailable") :
                    !manager.hasResetDocument ? L("等待同步重置安排","Waiting for the reset schedule") :
                    L("暂无已公布的重置安排","No upcoming reset announced")
                Label(text,systemImage:"calendar").font(.system(size:20,weight:.semibold))
            }
            if manager.resetFetchFailed {
                Text(manager.hasResetDocument ? L("暂时无法刷新，显示上次同步的公告。","Refresh unavailable. Showing saved announcements.") :
                    L("稍后将自动重试。","Will retry automatically.")).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical,4)
    }

    private func scheduleText(_ event: ResetCalendarEvent) -> String {
        if let date=event.clockTime, let time=event.timeText(labels) { return labels.day(date)+"  "+time }
        if let day=event.plan.scheduledDay { return day.date+" · "+day.timeZone }
        return L("时间待定","Time to be announced")
    }

    private func monthGrid(_ first:Date,activeDay:Date?,dated:[Date:[ResetCalendarEvent]],rowHeight:CGFloat) -> some View {
        let offset=(calendar.component(.weekday,from:first)+5)%7
        let count=calendar.range(of:.day,in:.month,for:first)!.count
        let weeks=(offset+count+6)/7
        let symbols=AppLanguage.chinese ? ["一","二","三","四","五","六","日"] : ["M","T","W","T","F","S","S"]
        return VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(labels.month(first)).font(.system(size:24,weight:.semibold,design:.rounded))
                Spacer()
                monthButton(-1,first:first,dated:dated)
                monthButton(1,first:first,dated:dated)
            }
            HStack(spacing:0) {
                ForEach(symbols.indices,id:\.self) { i in Text(symbols[i]).frame(maxWidth:.infinity) }
            }.font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary).padding(.vertical,8).background(BuddyPalette.inset,in:RoundedRectangle(cornerRadius:10))
            VStack(spacing:0) {
                ForEach(0..<weeks,id:\.self) { week in
                    Divider()
                    HStack(spacing:0) {
                        ForEach(0..<7,id:\.self) { weekday in
                            let index=week*7+weekday-offset
                            if index>=0 && index<count, let date=calendar.date(byAdding:.day,value:index,to:first) {
                                dayCell(date,number:index+1,events:dated[date] ?? [],activeDay:activeDay)
                            } else { Color.clear.frame(maxWidth:.infinity) }
                        }
                    }.frame(height:rowHeight)
                }
                Divider()
            }
            HStack(spacing:16) {
                ForEach([ResetCalendarKind.bankedReset,.quotaReset],id:\.self) { kind in
                    Label { Text(kind.name) } icon: { Image(systemName:kind.symbol).foregroundStyle(kind.ink) }
                }
            }.font(BuddyLayout.caption).foregroundStyle(BuddyPalette.secondary)
        }
    }

    private func monthButton(_ direction:Int,first:Date,dated:[Date:[ResetCalendarEvent]]) -> some View {
        Button {
            guard let month=calendar.date(byAdding:.month,value:direction,to:first),
                  let range=calendar.dateInterval(of:.month,for:month) else { return }
            selectedDay=dated.keys.filter { range.contains($0) }.min() ?? month
            selectedID=nil
        } label: { Image(systemName:direction<0 ? "chevron.left" : "chevron.right").frame(width:22,height:20) }
            .accessibilityLabel(direction<0 ? L("上个月","Previous month") : L("下个月","Next month"))
    }

    private func dayCell(_ date:Date,number:Int,events:[ResetCalendarEvent],activeDay:Date?) -> some View {
        let selected=activeDay.map { calendar.isDate(date,inSameDayAs:$0) } ?? false
        let today=calendar.isDate(date,inSameDayAs:now)
        let eventLabels = events.map { event in
            guard let basis = event.historyDateBasis(at: now) else { return event.kind.name }
            return "\(event.kind.name) (\(basis.placementLabel))"
        }
        return Button {
            selectedDay=date;selectedID=nil
        } label: {
            VStack(spacing:3) {
                Text(String(number)).font(.system(size:19,weight:selected ? .bold : .medium,design:.rounded)).monospacedDigit()
                    .overlay { if today { Circle().stroke(selected ? Color.white : BuddyPalette.accent,lineWidth:1.5).frame(width:32,height:32) } }
                HStack(spacing:3) {
                    ForEach([ResetCalendarKind.bankedReset,.quotaReset],id:\.self) { kind in
                        let matching = events.filter { $0.kind == kind }
                        if !matching.isEmpty {
                            Image(systemName:matching.allSatisfy { $0.latest.status == .cancelled } ? "xmark.circle" : kind.symbol)
                                .foregroundStyle(selected ? .white : kind.ink)
                        }
                    }
                    if events.count > 1 {
                        Text("\(events.count)").font(.system(size:10,weight:.semibold)).monospacedDigit()
                    }
                }.font(.system(size:12)).frame(height:12)
            }.frame(maxWidth:64).frame(height:58)
                .foregroundStyle(selected ? Color.white : BuddyPalette.ink)
                .background(selected ? BuddyPalette.solid : events.isEmpty ? .clear : BuddyPalette.inset,
                            in:RoundedRectangle(cornerRadius:13,style:.continuous))
                .frame(maxWidth:.infinity)
                .padding(.horizontal,2).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(labels.day(date)+(eventLabels.isEmpty ? "" : " · "+eventLabels.joined(separator:", ")))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func eventDetail(_ event:ResetCalendarEvent,large:Bool) -> some View {
        VStack(alignment:.leading,spacing:10) {
            ResetCalendarTicket(event:event, now:now, labels:labels, large:large)
            ForEach(event.notices) { note in
                VStack(alignment:.leading,spacing:9) {
                    Text(note.timestampBasis == .collected ? L("收录时间","Collected") : L("公告发布","Announcement published"))
                        .font(.system(size:14,weight:.medium))
                    Text(labels.stamp(note.publishedAt)).font(.system(size:19,weight:.semibold)).monospacedDigit()
                    Text(note.body).font(.system(size:14)).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                    if !note.appliesTo.isEmpty { Text(note.appliesTo).font(.callout).foregroundStyle(.secondary) }
                    if note.sourceURL != nil {
                        Button { manager.openSource(for:note) } label: { Label(L("查看原文","View source"),systemImage:"arrow.up.right") }
                            .buttonStyle(.link)
                    }
                }.padding(large ? 21 : 16).frame(maxWidth:.infinity,alignment:.leading)
                    .padding(.top,11).background(BubblePaper().fill(event.kind == .bankedReset ? BuddyPalette.selection : BuddyPalette.warningFill))
            }
        }
    }
}

private struct ResetCalendarTicket: View {
    let event: ResetCalendarEvent
    let now: Date
    let labels: CalendarLabels
    let large: Bool

    private var timeLabel: String {
        if event.latest.status != .scheduled && event.sortDate != nil { return L("原定时间","Originally scheduled") }
        return event.kind == .bankedReset ? L("发放时间","Grant time") : L("重置时间","Reset time")
    }
    private var status: String? {
        switch event.latest.status {
        case .cancelled: return L("已取消","Cancelled")
        case .completed: return event.awaitingOfficialConfirmation ? L("待确认","Awaiting confirmation") : L("已完成","Completed")
        case .scheduled: return event.isUpcoming(at:now) || (event.sortDate == nil && event.latest.expiresAt>now) ? nil : L("待确认","Awaiting confirmation")
        }
    }
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:large ? 13 : 9) {
                Text(event.latest.status == .scheduled ? event.actionTitle : event.kind.name)
                    .font(.system(size:large ? 28 : 21,weight:.bold))
                if let status { Text(status).font(.subheadline) }
                Divider().overlay(Color.white.opacity(0.65))
                Text(timeLabel).font(.system(size:13,weight:.medium))
                if let date=event.clockTime, let time=event.timeText(labels) {
                    Text(labels.day(date)).font(.system(size:large ? 22 : 18,weight:.semibold))
                    Text(time).font(.system(size:large ? 42 : 30,weight:.bold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                } else if let day=event.plan.scheduledDay {
                    Text(day.date).font(.system(size:20,weight:.semibold))
                    Text(day.timeZone+" · "+L("时分待定","Time pending")).font(.callout)
                } else {
                    Text(event.latest.status == .scheduled ? L("具体时间待定","Time to be announced") : L("具体时间未公布","Time not published"))
                        .font(.system(size:20,weight:.semibold))
                }
                Divider().overlay(Color.white.opacity(0.65))
                Text(event.kind == .bankedReset ? L("可留待需要时使用。","Use when needed.") : L("适用账户的额度自动恢复。","Quota refreshes for eligible accounts."))
                    .font(.system(size:13))
            }.padding(large ? 23 : 16).frame(maxWidth:.infinity,alignment:.leading)
            Rectangle().fill(Color.clear).frame(width:1)
                .overlay(Path { p in p.move(to:.zero);p.addLine(to:CGPoint(x:0,y:1000)) }.stroke(.white.opacity(0.65),style:StrokeStyle(lineWidth:1,dash:[5,5])).clipped())
            Group {
                if event.kind == .bankedReset, let glyph=BuddyBrand.sidebarHeadGlyph {
                    Image(nsImage:glyph).renderingMode(.template).resizable().scaledToFit()
                } else { Image(systemName:event.kind.symbol).resizable().scaledToFit() }
            }.foregroundStyle(.black.opacity(0.22)).shadow(color:.white.opacity(0.35),radius:0,y:1)
                .frame(width:large ? 40 : 30,height:large ? 40 : 30).frame(width:large ? 80 : 54).accessibilityHidden(true)
        }.fixedSize(horizontal:false,vertical:true).foregroundStyle(.white)
            .frame(maxWidth:.infinity,minHeight:large ? 268 : 190,alignment:.leading)
            .background(TicketPaper().fill(LinearGradient(colors:[event.kind.paper,event.kind.paper.opacity(0.92)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .shadow(color:.black.opacity(0.13),radius:5,y:3))
    }
}

private struct TicketPaper: Shape {
    func path(in rect:CGRect) -> Path {
        var path=Path()
        let r:CGFloat=14
        path.move(to:CGPoint(x:r,y:0))
        path.addLine(to:CGPoint(x:rect.width-r,y:0))
        path.addQuadCurve(to:CGPoint(x:rect.width,y:r),control:CGPoint(x:rect.width-r,y:r))
        path.addLine(to:CGPoint(x:rect.width,y:rect.height/2-r))
        path.addQuadCurve(to:CGPoint(x:rect.width,y:rect.height/2+r),control:CGPoint(x:rect.width-2*r,y:rect.height/2))
        path.addLine(to:CGPoint(x:rect.width,y:rect.height-r))
        path.addQuadCurve(to:CGPoint(x:rect.width-r,y:rect.height),control:CGPoint(x:rect.width-r,y:rect.height-r))
        path.addLine(to:CGPoint(x:r,y:rect.height))
        path.addQuadCurve(to:CGPoint(x:0,y:rect.height-r),control:CGPoint(x:r,y:rect.height-r))
        path.addLine(to:CGPoint(x:0,y:rect.height/2+r))
        path.addQuadCurve(to:CGPoint(x:0,y:rect.height/2-r),control:CGPoint(x:2*r,y:rect.height/2))
        path.addLine(to:CGPoint(x:0,y:r))
        path.addQuadCurve(to:CGPoint(x:r,y:0),control:CGPoint(x:r,y:r))
        path.closeSubpath()
        return path
    }
}

private struct BubblePaper: Shape {
    func path(in rect:CGRect) -> Path {
        let body=CGRect(x:0,y:10,width:rect.width,height:max(0,rect.height-10))
        var path=Path(roundedRect:body,cornerRadius:12)
        path.move(to:CGPoint(x:24,y:11))
        path.addLine(to:CGPoint(x:47,y:0))
        path.addLine(to:CGPoint(x:42,y:11))
        path.closeSubpath()
        return path
    }
}
