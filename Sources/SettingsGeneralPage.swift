import AppKit
import SwiftUI

struct SettingsGeneralPage: View {
    let reminders: ResetReminderManager
    let appearance: AppearanceSettings
    let login: LoginModel
    let updates: UpdateManager
    let pets: BuddyPetsController
    private let network:BuddyNetworkSettings
    private let tags:PetTagStore
    private let sample:Bool
    @StateObject private var storage: ApplicationStorageModel
    init(reminders: ResetReminderManager,appearance: AppearanceSettings,login: LoginModel,updates: UpdateManager,pets: BuddyPetsController,storage: ApplicationStorageModel? = nil,sample:Bool = false) {
        self.appearance = appearance
        self.sample=sample;self.reminders=reminders;self.login=login;self.updates=updates;self.pets=pets
        if sample {
            let prefs=UsagePreviewPreferences();network=BuddyNetworkSettings(preferences:prefs,now:Date(timeIntervalSince1970:1791849600))
            network.record(.tags,bytes:1_200_000,complete:true);network.record(.preview,bytes:53_000_000,complete:true);network.record(.petPackage,bytes:140_000_000,complete:true)
            tags=PetTagStore(preferences:prefs,client:PetTagPreviewClient())
            tags.usePreview(.init(schemaVersion:1,revision:1,facets:[]),rows:[:])
        } else { network = .shared;tags = .shared }
        _storage=StateObject(wrappedValue:storage ?? ApplicationStorageModel())
    }
    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 850
            let columns = wide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: BuddyLayout.sectionGap))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: BuddyLayout.sectionGap))
            let preferenceHeight = wide ? min(350, max(314, proxy.size.height * 0.35)) : 0
            let dataHeight = wide ? min(520, max(412, proxy.size.height * 0.52)) : 0
            ScrollView {
                VStack(alignment: .leading, spacing: BuddyLayout.sectionGap) {
                    columns {
                        GeneralDashboardPreferences(reminders: reminders, login: login, appearance: appearance, minimumHeight: preferenceHeight)
                        GeneralUpdatesView(updates: updates, minimumHeight: preferenceHeight)
                    }.fixedSize(horizontal: false, vertical: true)
                    columns {
                        ApplicationStorageView(storage: storage, pets: pets, updates: updates, minimumHeight: dataHeight)
                        BuddyNetworkSettingsView(settings: network, tags: tags, sample: sample, minimumHeight: dataHeight)
                    }.fixedSize(horizontal: false, vertical: true)
                }
                .padding(BuddyLayout.pageInset)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .center)
            }
        }
        .onAppear { login.refresh(); storage.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
    }
}

private struct GeneralDashboardPreferences:View {
    @ObservedObject var reminders:ResetReminderManager
    @ObservedObject var login:LoginModel
    @ObservedObject var appearance: AppearanceSettings
    let minimumHeight: CGFloat
    var body:some View {
        GeneralSection(L("应用偏好", "Preferences"),symbol:"slider.horizontal.3",minimumHeight:minimumHeight) {
            VStack(alignment:.leading,spacing:12) {
                GeneralPreferenceRow(title:L("开机启动", "Launch at login"),detail:L("登录 Mac 后自动打开。", "Open when you log into your Mac."),selection:Binding(get:{login.enabled},set:{login.set($0)})).frame(minHeight:55).disabled(login.updating)
                if let message=login.message {Text(message).font(.system(size:11)).foregroundStyle(.secondary)}
                if login.requiresApproval {Button(L("打开系统登录项", "Open Login Items")) {login.openSettings()}.buttonStyle(.link)}
                Divider()
                GeneralPreferenceRow(title:L("系统提醒", "System alerts"),detail:reminders.acceptsAnyMessages ? L("推送所选消息类型。", "Notify for selected message types.") : L("开启消息通知后可用。", "Enable messages first."),selection:Binding(get:{reminders.acceptsAnyMessages && reminders.enabled},set:{reminders.setEnabled($0)})).frame(minHeight:55).disabled(!reminders.acceptsAnyMessages)
                if let message=reminders.message {Text(message).font(.system(size:11)).foregroundStyle(.secondary)}
                Divider()
                HStack(spacing: 12) {
                    Text(L("外观", "Appearance")).font(.system(size: 15, weight: .medium))
                    Spacer(minLength: 0)
                    AppearancePicker(selection: $appearance.mode)
                }.frame(minHeight: 44)
            }
        }
    }
}

private struct AppearancePicker: View {
    @Binding var selection: BuddyAppearance

    var body: some View {
        HStack(spacing: 4) {
            ForEach(BuddyAppearance.allCases, id: \.self) { mode in
                let selected = selection == mode
                Button { selection = mode } label: {
                    VStack(spacing: 5) {
                        Image(systemName: symbol(mode)).font(.system(size: 15, weight: .medium))
                            .frame(height: 18).accessibilityHidden(true)
                        Text(mode.title).font(.system(size: 12, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .frame(width: 72, height: 54)
                    .foregroundStyle(selected ? BuddyPalette.accent : BuddyPalette.secondary)
                    .background(selected ? BuddyPalette.raised : .clear,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("buddy-appearance-" + mode.rawValue)
            }
        }
        .padding(4).background(BuddyPalette.inset, in: RoundedRectangle(cornerRadius: 11))
        .accessibilityElement(children: .contain).accessibilityLabel(L("外观","Appearance"))
    }

    private func symbol(_ mode: BuddyAppearance) -> String {
        switch mode {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
}
