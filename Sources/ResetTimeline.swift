import Combine
import Foundation

/// A single, read-only view of the announcement feed and app clock. Selection
/// and simulations live in their respective views, never in the shared feed.
@MainActor final class ResetTimeline: ObservableObject {
    struct Snapshot {
        let now: Date
        let schedule: ResetCalendarSchedule

        init(now: Date, records: [ResetAnnouncement]) {
            self.now = now
            schedule = ResetCalendarSchedule(records: records, now: now)
        }
    }

    @Published private(set) var snapshot: Snapshot

    init(clock: Published<Date>.Publisher, now: Date, reminders: ResetReminderManager) {
        snapshot = Snapshot(now: now, records: reminders.resetCalendarRecords)
        clock.removeDuplicates()
            .combineLatest(reminders.resetCalendarRecordUpdates)
            .dropFirst()
            .map { Snapshot(now: $0, records: $1) }
            .assign(to: &$snapshot)
    }
}
