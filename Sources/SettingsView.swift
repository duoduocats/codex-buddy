import SwiftUI
import AppKit
import QuartzCore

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
    @State private var slideOnChange = false
    private var page: BuddyPage { selection ?? initialPage }

    var body: some View {
        HStack(spacing:0) {
            sidebar
            Rectangle().fill(BuddyPalette.hairline).frame(width:1).accessibilityHidden(true)
            SettingsPagesHost(page:page,transitionOrder:BuddyPage.allCases,slideOnChange:slideOnChange,keepMounted:.pets) { item in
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
            SidebarNavigation(selection:page) { next, slide in
                slideOnChange = slide
                selection = next
            }.padding(.bottom,14)
        }
        .frame(width:164)
        .background(BuddyPalette.navigation)
    }
}

private struct SidebarNavigation: View {
    let selection: BuddyPage
    let select: (BuddyPage, Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var focus: BuddyPage?
    @State private var hovered: BuddyPage?
    @GestureState private var drag: BuddyNavigationMotion.Sidebar.Press?
    @State private var heldSince: Date?
    private let pages = BuddyPage.allCases

    var body: some View {
        GeometryReader { proxy in
            let rail = BuddyNavigationMotion.Sidebar(height:proxy.size.height,count:pages.count)
            let side = rail.geometry.itemWidth
            let press = drag.flatMap {
                rail.visual(start:$0.start,location:$0.location,reduceMotion:reduceMotion)
            }
            let active = press?.previewIndex ?? pages.firstIndex(of:selection) ?? 0
            ZStack(alignment:.top) {
                lens(rail,press:press,active:active)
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
                    if state == nil {
                        state = .init(at:value.startLocation,time:value.time)
                    }
                    state?.move(to:value.location)
                }
                .onEnded { value in
                    guard isEnabled, let index = rail.visual(start:value.startLocation,location:value.location,
                                                             reduceMotion:reduceMotion)?.previewIndex else { return }
                    // SwiftUI may reset GestureState before onEnded. Only a
                    // vertical drag needs a directional page transition.
                    choose(pages[index],slide:BuddyNavigationMotion.Sidebar.Press.isDrag(value.translation.height))
                })
            .task(id:drag?.began) {
                guard let began = drag?.began, !reduceMotion else { return }
                do { try await Task.sleep(for:.milliseconds(125)) } catch { return }
                guard !Task.isCancelled else { return }
                heldSince = began
            }
            .frame(maxWidth:.infinity,alignment:.top)
        }
    }

    private func lens(_ rail:BuddyNavigationMotion.Sidebar,press:BuddyNavigationMotion.VisualState?,active:Int) -> some View {
        let side = rail.geometry.itemWidth
        let shape = RoundedRectangle(cornerRadius:side * 0.23,style:.continuous)
        let lifted = drag?.lifted(heldSince:heldSince) == true ? press : nil
        let held = lifted != nil
        let center = lifted?.center ?? rail.geometry.center(active)
        let pointer = held ? drag : nil
        let pull = pointer.map {
            rail.pull(start:$0.start,location:$0.location,reduceMotion:reduceMotion)
        } ?? .zero
        let animate = !reduceMotion && NSApp.currentEvent?.type != .keyDown
        let lift = Animation.spring(response:held ? 0.2 : 0.26,dampingFraction:0.87)

        // Keep a single surface alive from rest through press and release.
        // A fixed layout frame lets position and lift settle independently.
        let surface = shape.fill(BuddyPalette.selection)
            .overlay {
                if #available(macOS 26.0,*), held && !reduceTransparency && contrast != .increased {
                    Color.clear.glassEffect(.regular.tint(BuddyPalette.accent.opacity(0.12)),in:shape)
                        .transition(.opacity)
                }
            }
            .overlay(shape.strokeBorder(contrast == .increased ? BuddyPalette.accent : .clear))
            .frame(width:side,height:side)
            .scaleEffect(lifted?.stretch ?? 1)
            .offset(pull)
            .animation(animate ? lift : nil,value:held)
            .padding(SidebarTrack.margin)
        return SidebarTrack(surface:AnyView(surface),rail:rail,center:center,
                            tracking:pointer?.moved == true,animate:animate)
            .frame(width:side + 2 * SidebarTrack.margin,height:rail.geometry.width + 2 * SidebarTrack.margin)
            .frame(width:side,height:rail.geometry.width)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func choose(_ page: BuddyPage, slide: Bool = false) {
        if selection != page { select(page,slide) }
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

/// Only the lens moves. Its layer can keep travelling while AppKit lays out
/// the destination page. The button frames and gesture coordinates stay fixed.
private struct SidebarTrack:NSViewRepresentable {
    static let margin:CGFloat = 16
    let surface:AnyView
    let rail:BuddyNavigationMotion.Sidebar
    let center:CGFloat
    let tracking:Bool
    let animate:Bool

    func makeCoordinator() -> NSHostingView<AnyView> { NSHostingView(rootView:surface) }

    func makeNSView(context:Context) -> NSView {
        let track=NSView()
        track.wantsLayer=true
        context.coordinator.sizingOptions=[]
        track.addSubview(context.coordinator)
        return track
    }

    func updateNSView(_ track:NSView,context:Context) {
        let lens=context.coordinator
        lens.rootView=surface
        let side=rail.geometry.itemWidth
        let size=side + 2 * Self.margin
        // AppKit measures from the bottom of the rail, SwiftUI from the top.
        let target=CGRect(x:0,y:rail.geometry.width-center-side/2,width:size,height:size)
        let previous=lens.frame
        let layer=lens.layer
        let key="sidebarTravel"
        if !animate { layer?.removeAnimation(forKey:key) }
        guard previous != target else { return }
        // The model frame is already at the last destination. On a second
        // click continue from the on-screen position, even during a reversal.
        var delta = previous.minY - target.minY
        if let layer, layer.animation(forKey:key) != nil, let live=layer.presentation() {
            delta += live.position.y - layer.position.y
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        lens.frame=target
        layer?.removeAnimation(forKey:key)
        guard animate, previous.size == target.size, track.window != nil, let layer, abs(delta)>0.5 else { return }
        let move=CABasicAnimation(keyPath:"position.y")
        move.isAdditive=true
        move.fromValue=delta
        move.toValue=0
        move.duration=tracking ? 0.05 : BuddyNavigationMotion.Sidebar.travelDuration(distance:delta,stride:rail.geometry.stride)
        move.timingFunction=tracking ? CAMediaTimingFunction(name:.easeOut) :
            CAMediaTimingFunction(controlPoints:0.24,0.12,0.32,1)
        layer.add(move,forKey:key)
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
