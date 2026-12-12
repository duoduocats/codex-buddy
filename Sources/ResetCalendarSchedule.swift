import Foundation

struct ResetCalendarEvent: Identifiable {
    let id: String
    let kind: ResetCalendarKind
    /// Latest first. Status and schedule come from the latest lifecycle update.
    let notices: [ResetAnnouncement]
    var latest: ResetAnnouncement { notices[0] }

    // Only the last known plan can be retained as an explicitly *original*
    // date on completion/cancellation. An undated reschedule clears the plan.
    var plan: ResetAnnouncement {
        if latest.status == .scheduled || latest.scheduledAt != nil || latest.scheduledDay != nil || latest.scheduledAround != nil { return latest }
        return notices.first { $0.status == .scheduled } ?? latest
    }

    private var isDecemberResetNotice: Bool {
        plan.id == "tibo-global-reset-2026-12-01" && plan.revision == 1 &&
            plan.sourceURL?.absoluteString == "https://x.com/thsottiaux/status/2127647342405054646"
    }

    var estimatedTime: Date? {
        if let estimate = plan.scheduledAround { return estimate }
        // The published v1 record gives "around Dec 1, 4 pm Pacific" in its
        // curated body, before the feed supported structured estimates.
        guard isDecemberResetNotice, plan.scheduledAt == nil, plan.scheduledDay == nil else { return nil }
        return Date(timeIntervalSince1970: 1_796_169_600) // Dec 2 00:00 UTC
    }
    var clockTime: Date? { plan.scheduledAt ?? estimatedTime }
    var explicitlyGlobal: Bool {
        kind == .quotaReset && (plan.type == "globalReset" || isDecemberResetNotice ||
            (plan.resetEffect == .immediateQuotaReset && plan.globalScopeID != nil))
    }

    func day(in calendar: Calendar) -> Date? {
        clockTime.map { calendar.startOfDay(for: $0) } ?? plan.scheduledDay?.start(in: calendar.timeZone)
    }

    var sortDate: Date? { clockTime ?? plan.scheduledDay?.sourceStart }

    // Undated, still-open plans stay pending. Once historical, their notice
    // can be placed on the calendar without giving the reset a made-up time.
    func historyDateBasis(at now: Date) -> ResetTimestampBasis? {
        guard sortDate == nil else { return nil }
        if latest.status == .scheduled && latest.expiresAt > now { return nil }
        return latest.timestampBasis
    }

    func displayDay(in calendar: Calendar, at now: Date) -> Date? {
        if let planDay = day(in: calendar) { return planDay }
        guard historyDateBasis(at: now) != nil else { return nil }
        return calendar.startOfDay(for: latest.publishedAt)
    }

    // These legacy completion flags were assigned on expiry, without an
    // official confirmation. Preserve the announcement and its uncertainty.
    var awaitingOfficialConfirmation: Bool {
        switch (latest.id, latest.revision) {
        case ("tibo-reset-2026-09-04-astra-banked", 1), ("tibo-day-21-reset", 2): return true
        default: return false
        }
    }

    func isUpcoming(at now: Date) -> Bool {
        guard latest.status == .scheduled, latest.expiresAt > now else { return false }
        if let time = clockTime { return time > now }
        guard let day = plan.scheduledDay, let start = day.sourceStart, let zone = TimeZone(identifier: day.timeZone) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(byAdding: .day, value: 1, to: start).map { $0 > now } ?? false
    }
}

struct ResetCalendarSchedule {
    let events: [ResetCalendarEvent]
    let next: ResetCalendarEvent?
    let nextGlobalTimedReset: ResetCalendarEvent?
    let pending: [ResetCalendarEvent]

    func eventsByDay(in calendar: Calendar, at now: Date) -> [Date: [ResetCalendarEvent]] {
        let ordered = events.sorted {
            ($0.sortDate ?? $0.latest.publishedAt, $0.id) < ($1.sortDate ?? $1.latest.publishedAt, $1.id)
        }
        var days: [Date: [ResetCalendarEvent]] = [:]
        for event in ordered {
            if let day = event.displayDay(in: calendar, at: now) { days[day, default: []].append(event) }
        }
        return days
    }

    init(records: [ResetAnnouncement], now: Date) {
        let notices = records.filter { ["message","globalReset"].contains($0.type) && $0.publishedAt <= now }
        let byID = Dictionary(uniqueKeysWithValues: notices.map { ($0.id, $0) })
        let groups = Dictionary(grouping: notices) { notice in
            var id = notice.id
            var seen = Set<String>()
            while let parent = byID[id]?.relatedEventID, seen.insert(id).inserted { id = parent }
            return id
        }
        let events = groups.compactMap { id, group -> ResetCalendarEvent? in
            let ordered = group.sorted {
                if $0.publishedAt != $1.publishedAt { return $0.publishedAt > $1.publishedAt }
                if $0.status == .scheduled && $1.status != .scheduled { return false }
                if $0.status != .scheduled && $1.status == .scheduled { return true }
                return $0.id < $1.id
            }
            guard let kind = ordered.compactMap(Self.kind).first, ordered[0].resetEffect != .other else { return nil }
            return ResetCalendarEvent(id: id, kind: kind, notices: ordered)
        }.sorted { ($0.latest.publishedAt, $0.id) > ($1.latest.publishedAt, $1.id) }
        self.events = events
        let upcoming = events.filter { $0.isUpcoming(at: now) }.sorted { ($0.sortDate!, $0.id) < ($1.sortDate!, $1.id) }
        next = upcoming.first
        nextGlobalTimedReset = upcoming.first { $0.explicitlyGlobal && $0.clockTime != nil }
        pending = events.filter { $0.latest.status == .scheduled && $0.sortDate == nil && $0.latest.expiresAt > now }
    }

    private static func kind(_ notice: ResetAnnouncement) -> ResetCalendarKind? {
        if notice.resetEffect == .other { return nil }
        if let kind = notice.calendarKind { return kind }
        if notice.resetEffect == .immediateQuotaReset || notice.type == "globalReset" { return .quotaReset }
        // Display compatibility for identified, previously reviewed legacy announcements.
        // Never classify arbitrary titles, generic credits or challenge activity by keywords.
        return legacyKinds[notice.id].flatMap { $0.revision == notice.revision ? $0.kind : nil }
    }

    private static let legacyKinds: [String: (revision: Int, kind: ResetCalendarKind)] = [
        "tibo-business-banked-reset-2026-11-24": (1, .bankedReset),
        "tibo-global-reset-2026-12-01": (1, .quotaReset),
        "tibo-reset-2026-07-09-work-launch-reset": (1, .quotaReset),
        "tibo-reset-2026-07-10-launch-reset-1": (1, .quotaReset),
        "tibo-reset-2026-07-10-launch-reset-2": (1, .quotaReset),
        "tibo-reset-2026-07-12-banked-compensation": (1, .bankedReset),
        "tibo-reset-2026-07-13-7m-banked": (1, .bankedReset),
        "tibo-reset-2026-07-14-8m-reset": (1, .quotaReset),
        "tibo-reset-2026-07-15-9m-reset": (1, .quotaReset),
        "tibo-reset-2026-07-17-paid-reset": (1, .quotaReset),
        "tibo-reset-2026-07-21-10m-reset": (1, .quotaReset),
        "tibo-reset-2026-07-25-outage-reset": (1, .quotaReset),
        "tibo-reset-2026-07-27-paid-reset": (1, .quotaReset),
        "tibo-reset-2026-07-28-sol-efficiency-reset": (1, .quotaReset),
        "tibo-reset-2026-07-31-weekend-reset": (1, .quotaReset),
        "tibo-reset-2026-08-08-sol-paid-reset": (1, .quotaReset),
        "tibo-reset-2026-08-10-follow-up-reset": (1, .quotaReset),
        "tibo-reset-2026-08-12-15m-reset": (1, .quotaReset),
        "tibo-reset-2026-08-21-20m-banked": (1, .bankedReset),
        "tibo-reset-2026-08-23-usage-fix-reset": (1, .quotaReset),
        "tibo-reset-2026-08-27-usage-reset": (1, .quotaReset),
        "tibo-reset-2026-08-29-usage-fix-reset": (1, .quotaReset),
        "tibo-reset-2026-08-30-25m-reset": (1, .quotaReset),
        "tibo-reset-2026-09-03-astra-access-banked-plan": (1, .bankedReset),
        "tibo-reset-2026-09-04-astra-banked": (1, .bankedReset),
        "tibo-reset-2026-09-07-paid-astra-reset": (1, .quotaReset),
        "tibo-reset-2026-09-12-astra-propagated": (1, .quotaReset),
        "tibo-reset-2026-09-22-sol-luna-banked": (1, .bankedReset),
        "tibo-reset-2026-09-26-propagated": (1, .quotaReset),
        "chatgpt-global-reset-2026-10-02": (2, .quotaReset),
        "tibo-day-2-reset": (1, .quotaReset),
        "tibo-day-3-bank-reset": (2, .bankedReset),
        "tibo-day-6-global-reset": (2, .quotaReset),
        "tibo-day-8-global-reset": (2, .quotaReset),
        "tibo-day-10-reset": (2, .quotaReset),
        "tibo-day-13-reset": (2, .quotaReset),
        "tibo-day-15-reset": (1, .quotaReset),
        "tibo-day-17-reset": (1, .quotaReset),
        "tibo-day-18-reset": (1, .quotaReset),
        "tibo-day-20-reset": (2, .quotaReset),
        "tibo-day-21-reset": (2, .quotaReset),
        "tibo-day-23-reset": (2, .quotaReset),
        "tibo-day-27-banked-reset": (1, .bankedReset),
        "tibo-day-28-banked-reset": (1, .bankedReset),
        "tibo-reset-2026-11-12-banked-activation": (1, .bankedReset),
    ]
}
