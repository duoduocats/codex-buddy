import Combine
import ServiceManagement

@MainActor protocol LoginItemServicing {
    var status: SMAppService.Status { get }
    func register() async throws
    func unregister() async throws
    func openSettings()
}

@MainActor struct SystemLoginItemService: LoginItemServicing {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() async throws {
        try await Task.detached(priority:.userInitiated) { try SMAppService.mainApp.register() }.value
    }
    func unregister() async throws {
        try await Task.detached(priority:.userInitiated) { try SMAppService.mainApp.unregister() }.value
    }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

@MainActor final class LoginModel: ObservableObject {
    @Published private(set) var enabled = false
    @Published private(set) var message: String?
    @Published private(set) var requiresApproval = false
    @Published private(set) var updating = false
    private let preview: Bool
    private let service: LoginItemServicing
    private var operation: Task<Void,Never>?
    init(preview: Bool = false,service: LoginItemServicing? = nil) {
        self.preview = preview;self.service = service ?? SystemLoginItemService()
        refresh()
    }
    func refresh() {
        guard !preview else { return }
        let status = service.status
        if enabled != (status == .enabled) { enabled = status == .enabled }
        if requiresApproval != (status == .requiresApproval) { requiresApproval = status == .requiresApproval }
        let next = requiresApproval
            ? L("请在系统登录项中允许开机启动。", "Allow launch at login in System Settings.")
            : status == .notFound ? L("请将应用放在“应用程序”中，再开启。", "Move the app to Applications before enabling it.") : nil
        if message != next { message = next }
    }
    func set(_ value: Bool) {
        guard !updating else { return }
        if preview { enabled = value;return }
        refresh()
        if value && requiresApproval { openSettings();return }
        guard value != enabled else { return }
        updating = true
        operation = Task {
            defer { updating = false;operation = nil }
            do {
                if value { try await service.register() } else { try await service.unregister() }
                refresh()
            } catch {
                refresh()
                // An external change may complete the requested state before this operation.
                if enabled != value && !requiresApproval {
                    message = L("无法更新开机启动，请重试或检查系统登录项。", "Could not change launch at login. Retry or check System Settings.")
                }
            }
        }
    }
    func openSettings() { guard !preview else { return };service.openSettings() }
    func finishUpdate() async { await operation?.value }
}
