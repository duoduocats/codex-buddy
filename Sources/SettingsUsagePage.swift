import AppKit
import SwiftUI
import Combine

@MainActor struct SettingsUsagePage: View {
    @ObservedObject var navigation: UsageNavigationState
    let model: AppModel
    let trendInteraction: UsageTrendInteraction?
    @StateObject private var clock: UsageHeaderClock

    init(model: AppModel, navigation: UsageNavigationState, trendInteraction: UsageTrendInteraction? = nil) {
        self.model = model
        self.navigation = navigation
        self.trendInteraction = trendInteraction
        _clock = StateObject(wrappedValue: UsageHeaderClock(model: model))
    }
    private var page: UsageSubpage { navigation.page }
    var body: some View {
        GeometryReader { proxy in
            let layout = ForecastLayout(size:proxy.size)
            VStack(spacing:0) {
                HStack(spacing:12) {
                    Spacer(minLength:0)
                    if model.isDemonstrating {
                        Text(L("模拟数据", "Sample data")).font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
                            .padding(.horizontal,9).padding(.vertical,4).background(Color.primary.opacity(0.06),in:Capsule()).fixedSize()
                    }
                    Text(clock.timestamp).font(.system(size:13)).foregroundStyle(.secondary).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8).accessibilityIdentifier("usage-current-time")
                }.padding(.horizontal,28).padding(.top,12).padding(.bottom,8)
                RetainedPages(page:page) { item in
                    switch item {
                    case .trends: return AnyView(UsageTrendsPage(state:UsageTrendsPresentation(model:model),interaction:trendInteraction))
                    case .forecast: return AnyView(UsageForecastPage(state:UsageForecastPresentation(model:model)))
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .overlay(alignment:.trailing) {
                    if page == .forecast {
                        Rectangle().fill(BuddyPalette.hairline).frame(width:1)
                            .padding(.top,layout.compact ? 8 : 34)
                            .padding(.trailing,layout.inspectorWidth-1)
                            .allowsHitTesting(false)
                    }
                }
                // Both tabs share the whole content width, independent of the forecast inspector.
                BuddyPageRail(items:UsageSubpage.allCases.map {
                    BuddyNavigationItem(id:$0.rawValue,title:$0.title,symbol:$0.symbol)
                },selection:Binding(get:{page.rawValue},set:{if let next=UsageSubpage(rawValue:$0) {navigation.page=next}}),
                    prefix:"usage-tab-",title:L("用量页面", "Usage pages"))
            }
            .background(page == .forecast ? BuddyPalette.surface : BuddyPalette.canvas)
        }
    }
}

// Minute-only header projection; clock ticks never rebuild annual usage data.
@MainActor private final class UsageHeaderClock: ObservableObject {
    @Published private(set) var date: Date
    private var key: String
    private var subscription: AnyCancellable?
    private let day=DateFormatter(),time=DateFormatter()
    init(model:AppModel) {
        date=model.now;key=Self.key(model.now)
        subscription=model.$now.sink { [weak self] value in
            guard let self else { return }
            let next=Self.key(value);guard next != self.key else { return }
            self.key=next;self.date=value
        }
    }
    private static func key(_ date:Date) -> String {
        String(Int(date.timeIntervalSince1970/60))+"|"+TimeZone.autoupdatingCurrent.identifier+"|"+Locale.autoupdatingCurrent.identifier
    }
    var timestamp:String {
        for value in [day,time] { value.locale = .autoupdatingCurrent;value.timeZone = .autoupdatingCurrent }
        day.setLocalizedDateFormatFromTemplate("yMMMd");time.setLocalizedDateFormatFromTemplate("HHmm")
        return day.string(from:date)+" "+time.string(from:date)
    }
}
