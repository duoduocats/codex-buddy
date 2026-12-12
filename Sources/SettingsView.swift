import SwiftUI
import AppKit

enum BuddyPage: String, CaseIterable, Identifiable {
    case menuBar, overview, messages, pets, general
    var id: Self { self }
    var title: String {
        switch self {
        case .menuBar: return L("顶栏", "Menu Bar")
        case .overview: return L("用量", "Usage")
        case .pets: return L("宠物", "Pets")
        case .messages: return L("重置", "Resets")
        case .general: return L("通用", "General")
        }
    }
    var symbol: String {
        switch self {
        case .menuBar: return "menubar.rectangle"
        case .overview: return "chart.bar.fill"
        case .pets: return "pawprint.fill"
        case .messages: return "calendar"
        case .general: return "gearshape"
        }
    }
}

struct SettingsView: View {
    static let width: CGFloat = 1240
    static let height: CGFloat = 1000
    static let minimumSize = NSSize(width:960,height:540)
    static func preferredHeight(for page: BuddyPage) -> CGFloat {
        height
    }
    static func fittedHeight(for page: BuddyPage,availableHeight: CGFloat) -> CGFloat {
        min(preferredHeight(for:page),max(minimumSize.height,availableHeight-80))
    }
    let model: AppModel
    @StateObject var login = LoginModel()
    var updates: UpdateManager = .shared
    var pets: BuddyPetsController = .shared
    var initialPage: BuddyPage = .overview
    var initialUsageSubpage: UsageSubpage = .defaultPage
    var trendInteraction: UsageTrendInteraction? = nil
    var previewFramesChanged: ([UsagePreviewAnchor: CGRect]) -> Void = { _ in }
    var pageChanged: (BuddyPage) -> Void = { _ in }
    @StateObject private var usageNavigation = UsageNavigationState()
    @State private var selection: BuddyPage?
    private var page: BuddyPage { selection ?? initialPage }

    var body: some View {
        HStack(spacing:0) {
            sidebar
            Rectangle().fill(BuddyPalette.hairline).frame(width:1).accessibilityHidden(true)
            SettingsPagesHost(page:page) { item in
                switch item {
                case .menuBar:
                    return AnyView(SettingsOverviewPage(settings:model.panelSettings,reminders:model.reminders,
                        previewFramesChanged:previewFramesChanged))
                case .overview:
                    return AnyView(SettingsUsagePage(model:model,navigation:usageNavigation,trendInteraction:trendInteraction))
                case .pets: return AnyView(BuddyPetsPage(controller:pets,updates:updates))
                case .messages: return AnyView(ResetCalendarPage(manager:model.reminders,timeline:model.resetTimeline,sample:model.isDemonstrating))
                case .general: return AnyView(SettingsGeneralPage(reminders:model.reminders,appearance:model.appearance,login:login,updates:updates,pets:pets,sample:model.isDemonstrating))
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(BuddyPalette.canvas)
        }.buddyInterface()
            .frame(minWidth:Self.minimumSize.width,idealWidth:Self.width,maxWidth:.infinity,
                   minHeight:Self.minimumSize.height,idealHeight:Self.height,maxHeight:.infinity)
            .onAppear {
                usageNavigation.configure(initialUsageSubpage)
                syncUsageVisibility()
                pets.setVisible(page == .pets)
            }
            .onDisappear { pets.setVisible(false) }
            .onChange(of:page) { next in
                syncUsageVisibility()
                pets.setVisible(next == .pets)
                pageChanged(next)
            }
            .onChange(of:usageNavigation.page) { _ in syncUsageVisibility() }
    }
    private func syncUsageVisibility() { model.setUsageTrendsVisible(page == .overview && usageNavigation.page == .trends) }
    private var sidebar: some View {
        VStack(spacing: 0) {
            SidebarBrand().padding(.top, 30).padding(.bottom, 28)
            VStack(spacing: 6) {
                ForEach(BuddyPage.allCases) { item in
                    BuddySidebarButton(page: item, selected: page == item) {
                        if page != item { selection = item }
                    }
                }
            }.padding(.horizontal, 12)
            Spacer(minLength: 14)
        }
        .frame(width: 164).frame(maxHeight: .infinity)
        .background(BuddyPalette.navigation)
    }
}

private struct BuddySidebarButton: View {
    let page: BuddyPage
    let selected: Bool
    let select: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                Image(systemName: page.symbol)
                    .font(.system(size: 16, weight: .medium)).frame(width: 21)
                    .accessibilityHidden(true)
                Text(page.title).font(.system(size: 15, weight: selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(height: 46)
            .foregroundStyle(selected ? BuddyPalette.accent : BuddyPalette.ink)
            .background(selected ? BuddyPalette.selection : hovered ? BuddyPalette.hover : .clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .leading) {
                if selected { Capsule().fill(BuddyPalette.accent).frame(width: 3, height: 19) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("buddy-page-" + page.rawValue)
    }
}

struct SettingsToggleRow: View {
    var title: String
    var detail: String
    var selection: Binding<Bool>
    var compact = false
    var body: some View {
        HStack(spacing:12) {
            VStack(alignment:.leading,spacing:5) {
                Text(title).font(.system(size:compact ? 12 : 13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                if !compact { Text(detail).font(.system(size:11)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal:false,vertical:true) }
            }.frame(maxWidth:.infinity,alignment:.leading)
            Toggle(title,isOn:selection).labelsHidden().toggleStyle(.switch).controlSize(compact ? .small : .regular).accessibilityHint(detail).help(detail)
        }.frame(minHeight:compact ? 30 : 44)
    }
}
struct SettingsSegments: View {
    var labels: [String]
    @Binding var selection: Int
    var accessibilityLabel: String
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        HStack(spacing:2) {
            ForEach(labels.indices,id:\.self) { index in
                Button { selection = index } label: {
                    Text(labels[index]).font(.system(size:12,weight:.medium))
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                        .foregroundStyle(selection == index ? BuddyPalette.accent : BuddyPalette.secondary)
                        .background(selection == index ? BuddyPalette.raised : .clear,in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }.padding(3).background(BuddyPalette.inset,in:RoundedRectangle(cornerRadius:9)).opacity(enabled ? 1 : 0.5)
            .accessibilityElement(children:.contain).accessibilityLabel(accessibilityLabel)
    }
}
