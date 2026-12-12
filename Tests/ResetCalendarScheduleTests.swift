import Foundation

@main struct ResetCalendarScheduleTests {
    static func main() throws {
        let now=Date(timeIntervalSince1970:1796097600)
        let pub=now.addingTimeInterval(-3600), future=now.addingTimeInterval(86400)
        let text=ResetLocalizedText(zh:"公告",en:"Notice")
        func note(_ id:String, kind:ResetCalendarKind?=nil, status:ResetAnnouncementStatus = .scheduled,
                  at:Date?=nil, published:Date?=nil, parent:String?=nil, effect:ResetAnnouncementEffect?=nil,
                  day:ResetScheduleDay?=nil) -> ResetAnnouncement {
            ResetAnnouncement(id:id,revision:1,type:"message",status:status,scheduledAt:at,publishedAt:published ?? pub,
                              expiresAt:future.addingTimeInterval(86400),titleText:text,bodyText:text,
                              resetEffect:effect,relatedEventID:parent,calendarKind:kind,scheduledDay:day)
        }
        let bank=note("bank",kind:.bankedReset,at:future)
        let quota=note("quota",at:future.addingTimeInterval(3600),effect:.immediateQuotaReset)
        let tbd=note("undated",kind:.bankedReset)
        let unrelated=note("generic-credits",effect:.credits)
        let calendar=Calendar(identifier:.gregorian)
        var s=ResetCalendarSchedule(records:[unrelated,quota,bank,tbd],now:now)
        precondition(s.next?.id=="bank" && s.events.count==3 && s.pending.map(\.id)==["undated"])
        precondition(s.pending[0].day(in:calendar)==nil && s.pending[0].latest.publishedAt==pub)
        let move=note("later",published:now.addingTimeInterval(-60),parent:"bank")
        s=ResetCalendarSchedule(records:[bank,quota,move],now:now)
        precondition(s.next?.id=="quota" && s.pending.first?.id=="bank" && s.pending.first?.notices.count==2)
        let cancel=note("cancel",status:.cancelled,published:now,parent:"later")
        s=ResetCalendarSchedule(records:[cancel,bank,move],now:now)
        precondition(s.next==nil && s.pending.isEmpty && s.events.count==1 && s.events[0].day(in:calendar)==nil)
        s=ResetCalendarSchedule(records:[bank,note("done",status:.completed,published:now,parent:"bank")],now:now)
        precondition(s.next==nil && s.events[0].plan.scheduledAt==future)
        precondition(ResetCalendarSchedule(records:[bank],now:future).next==nil)
        let localDay=ResetScheduleDay(date:"2026-12-03",timeZone:"America/Los_Angeles")
        let dayOnly=note("day",kind:.quotaReset,day:localDay)
        s=ResetCalendarSchedule(records:[dayOnly],now:now)
        precondition(s.next?.plan.scheduledAt==nil && s.next?.plan.scheduledDay==localDay)
        var tokyo=calendar;tokyo.timeZone=TimeZone(identifier:"Asia/Tokyo")!
        precondition(tokyo.component(.day,from:s.events[0].day(in:tokyo)!)==3)
        precondition(ResetScheduleDay(date:"2026-02-31",timeZone:"UTC").sourceStart==nil)
        let legacy=note("tibo-reset-2026-11-12-banked-activation",status:.completed)
        let compensation=note("tibo-usage-plan-correction-2026-10-20")
        let history=ResetCalendarSchedule(records:[legacy,compensation],now:now)
        precondition(history.events.count==1 && history.events[0].kind == .bankedReset && history.next==nil)
        let boundary = Date(timeIntervalSince1970: 1_795_478_400 - 60) // one minute before UTC midnight
        let collected = ResetAnnouncement(id:"collected",revision:1,type:"message",status:.completed,
            publishedAt:boundary,expiresAt:future,titleText:text,bodyText:text,timestampBasis:.collected,calendarKind:.bankedReset)
        let published = note("published",kind:.quotaReset,status:.completed,published:boundary)
        let followUp = note("follow-up",status:.completed,published:boundary.addingTimeInterval(30),parent:"published")
        let fixture = ResetCalendarSchedule(records:[bank,tbd,published,collected,followUp],now:now)
        var utc = calendar
        utc.timeZone = TimeZone(secondsFromGMT:0)!
        for zoneCalendar in [utc,tokyo] {
            let placed = fixture.eventsByDay(in:zoneCalendar,at:now)
            let onNoticeDay = placed[zoneCalendar.startOfDay(for:boundary)] ?? []
            precondition(onNoticeDay.map(\.id) == ["collected","published"])
            precondition(onNoticeDay.map { $0.historyDateBasis(at:now) } == [.collected,.source])
            precondition(onNoticeDay.last?.notices.count == 2 && onNoticeDay.allSatisfy { $0.day(in:zoneCalendar) == nil })
            precondition(placed[zoneCalendar.startOfDay(for:future)]?.map(\.id) == ["bank"])
            precondition(placed.values.flatMap { $0 }.count == 3 && fixture.pending.map(\.id) == ["undated"])
        }
        precondition(utc.component(.day,from:boundary) != tokyo.component(.day,from:boundary))
        let expired=ResetCalendarSchedule(records:[tbd],now:future.addingTimeInterval(86400))
        precondition(expired.eventsByDay(in:utc,at:future.addingTimeInterval(86400))[utc.startOfDay(for:pub)]?.count == 1)
        let priorPlan=ResetCalendarSchedule(records:[bank,note("stopped",status:.cancelled,published:now,parent:"bank")],now:now)
        precondition(priorPlan.eventsByDay(in:utc,at:now).keys.sorted() == [utc.startOfDay(for:future)])
        precondition(priorPlan.events[0].historyDateBasis(at:now) == nil && priorPlan.next == nil)
        let estimate=ResetAnnouncement(id:"estimate",revision:1,type:"message",publishedAt:pub,expiresAt:future.addingTimeInterval(60),
                                       titleText:text,bodyText:text,calendarKind:.quotaReset,scheduledAround:future)
        let estimated=ResetCalendarSchedule(records:[estimate],now:now).next
        precondition(estimated?.clockTime==future && estimated?.estimatedTime==future && estimated?.latest.scheduledAt==nil)
        let december=ResetAnnouncement(id:"tibo-global-reset-2026-12-01",revision:1,type:"message",publishedAt:pub,expiresAt:future.addingTimeInterval(86400),
                                       titleText:text,bodyText:text,sourceURL:URL(string:"https://x.com/thsottiaux/status/2127647342405054646"))
        let legacyEstimate=ResetCalendarSchedule(records:[december],now:now).next
        precondition(legacyEstimate?.explicitlyGlobal==true && legacyEstimate?.estimatedTime==Date(timeIntervalSince1970:1796169600))
        let encoder=JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let wire=try encoder.encode(ResetAnnouncementDocument(schemaVersion:1,events:[dayOnly]))
        let decoded=try ResetAnnouncementDocument.decode(wire,now:now)
        precondition(decoded.events.first?.calendarKind == .quotaReset && decoded.events.first?.scheduledDay == localDay)
        let invalid=note("ambiguous",kind:.bankedReset,at:future,day:localDay)
        let bad=try encoder.encode(ResetAnnouncementDocument(schemaVersion:1,events:[invalid]))
        precondition((try? ResetAnnouncementDocument.decode(bad,now:now)) == nil)
        print("Reset calendar passed: distinct timestamps, date-only precision, pending, updates, cancellation, history and legacy credit classification")
    }
}
