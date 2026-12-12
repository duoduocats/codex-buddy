import Combine
import Foundation

enum BuddyAppearance: String, CaseIterable {
    case system, light, dark
}

@MainActor final class AppearanceSettings: ObservableObject {
    private let preferences: UserDefaults
    @Published var mode: BuddyAppearance {
        didSet {
            if mode != oldValue { preferences.set(mode.rawValue, forKey: "interfaceAppearance") }
        }
    }

    init(preferences: UserDefaults) {
        self.preferences = preferences
        mode = preferences.string(forKey: "interfaceAppearance").flatMap(BuddyAppearance.init) ?? .system
    }
}

// Settings can observe this store independently of quota reads, network
// activity and the refresh clock. Keep existing keys for upgrade compatibility.
@MainActor final class PanelSettings: ObservableObject {
    private let preferences: UserDefaults
    var chartVisibilityChanged: ((Bool) -> Void)?
    var resetVisibilityChanged: ((Bool) -> Void)?

    @Published var menuBarTheme: MenuBarTheme {
        didSet { preferences.set(menuBarTheme.rawValue,forKey:"menuBarTheme") }
    }
    @Published var menuShowsPercentage: Bool {
        didSet { preferences.set(menuShowsPercentage,forKey:"menuShowsPercentage") }
    }
    @Published var showDailyTokenUsage: Bool {
        didSet {
            preferences.set(showDailyTokenUsage,forKey:"showDailyTokenUsage")
            if showDailyTokenUsage != oldValue { chartVisibilityChanged?(showDailyTokenUsage) }
        }
    }
    @Published var dailyTokenRange: DailyTokenRange {
        didSet { preferences.set(dailyTokenRange.rawValue,forKey:"dailyTokenRange") }
    }
    @Published var showUsageShareButton: Bool {
        didSet { preferences.set(showUsageShareButton,forKey:"showUsageShareButton") }
    }
    @Published var showWeeklyShareButton: Bool {
        didSet { preferences.set(showWeeklyShareButton,forKey:"showWeeklyShareButton") }
    }
    @Published var quickUsageShare: Bool {
        didSet { preferences.set(quickUsageShare,forKey:"quickUsageShare") }
    }
    @Published var showResetDetails: Bool {
        didSet {
            preferences.set(showResetDetails,forKey:"showResetDetails")
            if showResetDetails != oldValue { resetVisibilityChanged?(showResetDetails) }
        }
    }
    @Published var resetDetailsOnlySoonest: Bool {
        didSet { preferences.set(resetDetailsOnlySoonest,forKey:"resetDetailsOnlySoonest") }
    }
    @Published var resetExpiryWindowDays: Int {
        didSet { preferences.set(resetExpiryWindowDays,forKey:"resetExpiryWindowDays") }
    }

    init(preferences: UserDefaults) {
        self.preferences = preferences
        self.menuBarTheme = (preferences.object(forKey:"menuBarTheme") as? String).flatMap(MenuBarTheme.init(rawValue:)) ?? .duoDuoCat
        self.menuShowsPercentage = preferences.bool(forKey:"menuShowsPercentage")
        self.showDailyTokenUsage = preferences.object(forKey:"showDailyTokenUsage") as? Bool ?? true
        self.dailyTokenRange = DailyTokenRange(rawValue:preferences.integer(forKey:"dailyTokenRange")) ?? .days14
        self.showUsageShareButton = preferences.object(forKey:"showUsageShareButton") as? Bool ?? true
        self.showWeeklyShareButton = preferences.object(forKey:"showWeeklyShareButton") as? Bool ?? true
        self.quickUsageShare = preferences.bool(forKey:"quickUsageShare")
        self.showResetDetails = preferences.bool(forKey:"showResetDetails")
        self.resetDetailsOnlySoonest = preferences.bool(forKey:"resetDetailsOnlySoonest")
        let savedExpiryDays = preferences.object(forKey:"resetExpiryWindowDays") as? Int ?? 7
        self.resetExpiryWindowDays = [1,3,7,14,30].contains(savedExpiryDays) ? savedExpiryDays : 7
    }
}
