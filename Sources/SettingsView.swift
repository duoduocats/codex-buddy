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
            SettingsPagesHost(page:page,transitionOrder:BuddyPage.allCases) { item in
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
        VStack(spacing:0) {
            SidebarBrand().padding(.top,30).padding(.bottom,28)
            SidebarNavigation(selection:Binding(get:{page}, set:{selection=$0}))
                .padding(.bottom,14)
        }
        .frame(width:164)
        .background(BuddyPalette.navigation)
    }
}

private struct SidebarNavigation: View {
    @Binding var selection: BuddyPage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var focus: BuddyPage?
    @State private var hovered: BuddyPage?
    @GestureState private var drag: BuddyNavigationMotion.VisualState?
    private let pages = BuddyPage.allCases
    private var settling: Animation? {
        reduceMotion ? nil : .spring(response:0.32,dampingFraction:0.78)
    }

    var body: some View {
        GeometryReader { proxy in
            let rail = BuddyNavigationMotion.Sidebar(height:proxy.size.height,count:pages.count)
            let side = rail.geometry.itemWidth
            let active = drag?.previewIndex ?? pages.firstIndex(of:selection) ?? 0
            let shape = RoundedRectangle(cornerRadius:side * 0.23,style:.continuous)
            ZStack(alignment:.top) {
                let diameter = drag?.width ?? side
                let center = drag?.center ?? rail.geometry.center(active)
                lens(shape)
                    .frame(width:diameter,height:diameter)
                    .offset(y:center - diameter / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .animation(settling,value:drag != nil)
                    .animation(settling,value:selection)
                VStack(spacing:rail.geometry.gap) {
                    ForEach(pages) { page in
                        button(page,side:side,highlighted:page == pages[active])
                    }
                }
            }
            .frame(width:side,height:rail.geometry.width,alignment:.top)
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance:0)
                .updating($drag) { value,state,transaction in
                    guard isEnabled else { return }
                    transaction.animation=nil
                    state = rail.visual(start:value.startLocation,location:value.location,reduceMotion:reduceMotion)
                }
                .onEnded { value in
                    guard isEnabled, let index = rail.visual(start:value.startLocation,location:value.location,
                                                             reduceMotion:reduceMotion)?.previewIndex else { return }
                    choose(pages[index])
                })
            .frame(maxWidth:.infinity,alignment:.top)
        }
    }

    @ViewBuilder private func lens(_ shape: RoundedRectangle) -> some View {
        let showGlass = drag != nil && !reduceTransparency && contrast != .increased
        if #available(macOS 26.0,*), showGlass {
            Color.clear.glassEffect(.regular.tint(BuddyPalette.accent.opacity(0.18)).interactive(!reduceMotion),in:shape)
                .transition(.opacity)
        } else {
            shape.fill(BuddyPalette.selection)
                .overlay(shape.strokeBorder(contrast == .increased ? BuddyPalette.accent : .clear))
        }
    }

    private func choose(_ page: BuddyPage) {
        if selection != page { selection=page }
        focus=page
    }

    private func button(_ page:BuddyPage,side:CGFloat,highlighted:Bool) -> some View {
        let hovering = page == hovered && drag == nil
        return Button { choose(page) } label: {
            VStack(spacing:side < 84 ? 6 : 8) {
                Image(systemName:page.symbol)
                    .font(.system(size:side < 84 ? 21 : 24,weight:.medium))
                    .frame(height:26).accessibilityHidden(true)
                Text(page.title).font(.system(size:14,weight:highlighted ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(highlighted || hovering ? BuddyPalette.accent : BuddyPalette.ink)
            .scaleEffect(hovering && !highlighted && !reduceMotion ? 1.045 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration:0.12),value:hovering)
            .padding(.horizontal,5).frame(width:side,height:side).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focus,equals:page)
        .onMoveCommand { direction in
            guard let index=pages.firstIndex(of:page) else { return }
            if direction == .up && index > 0 { choose(pages[index-1]) }
            if direction == .down && index+1 < pages.count { choose(pages[index+1]) }
        }
        .onHover { inside in
            if inside { hovered=page } else if hovered == page { hovered=nil }
        }
        .accessibilityAddTraits(selection == page ? .isSelected : [])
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
