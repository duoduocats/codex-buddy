import AppKit
import SwiftUI
import Combine
import Darwin

private func requireNativeCheck(_ value:Bool,_ message:String = "",line:Int = #line) {
    guard value else {
        fputs("Native UI check failed at line \(line): \(message)\n",stderr)
        fatalError("Native UI regression")
    }
}

// Native preview checks use synthetic data and independent in-memory settings.
private final class PreviewPreferences: UserDefaults {
    private var values: [String:Any] = [:]
    override func object(forKey key:String) -> Any? { values[key] }
    override func bool(forKey key:String) -> Bool { values[key] as? Bool ?? false }
    override func integer(forKey key:String) -> Int { values[key] as? Int ?? 0 }
    override func string(forKey key:String) -> String? { values[key] as? String }
    override func data(forKey key:String) -> Data? { values[key] as? Data }
    override func dictionary(forKey key:String) -> [String:Any]? { values[key] as? [String:Any] }
    override func set(_ value:Any?,forKey key:String) { values[key] = value }
    override func removeObject(forKey key:String) { values.removeValue(forKey:key) }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model: AppModel = {
        if ["--ui-check","--performance-check","--snapshot"].contains(where:CommandLine.arguments.contains) {
            return AppModel(preferences:PreviewPreferences(),client:UsageClient(credentialProvider:{
                fatalError("Synthetic previews must not read credentials")
            }))
        }
        return AppModel(forecastCache:.shared,forecastEvaluationStore:.shared)
    }()
    var item: NSStatusItem!
    let popover = QuotaPanel()
    var usageHosting: NSHostingController<UsageView>?
    let pets = BuddyPetsController.shared
    let login = LoginModel()
    let windowPresentation = MainWindowPresentation()
    var settingsPage: BuddyPage = .overview
    var settingsWindow: NSWindow?
    var challengeWindow: NSWindow?
    var subscription: AnyCancellable?
    private var lastStatusKey = ""
    var appearanceObservation: NSKeyValueObservation?
    private var appearanceSubscription: AnyCancellable?
    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--self-test") { selfTest(); return }
        if CommandLine.arguments.contains("--snapshot") { snapshot();return }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier:Bundle.main.bundleIdentifier ?? "com.duoduocat.codexbuddy").filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if let existing = others.first, !CommandLine.arguments.contains("--ui-check"), !CommandLine.arguments.contains("--performance-check") { existing.activate(options:[]);NSApp.terminate(nil);return }
        if CommandLine.arguments.contains("--ui-check"), !others.isEmpty {
            fputs("Native checks must use a separate validation bundle identity while Buddy is running.\n",stderr);exit(1)
        }
        appearanceSubscription = model.appearance.$mode.removeDuplicates().sink { mode in
            NSApp.appearance = mode.nativeAppearance
        }
        windowPresentation.finishedLaunching(initialWindowPlanned:CommandLine.arguments.contains("--show-settings") || CommandLine.arguments.contains("--show-challenge"))
        item = NSStatusBar.system.statusItem(withLength:34)
        model.reminders.onOpenPanel = { [weak self] in
            guard let self else { return }
            if !self.popover.isShown { self.togglePopover() }
        }
        model.challenge.onDisabled = { [weak self] in self?.challengeWindow?.close() }
        UpdateManager.shared.onNetworkRecovery = { [weak self] in
            self?.model.reminders.networkRecovered();self?.model.challenge.networkRecovered()
        }
        UpdateManager.shared.prepareForInstallation = { [weak self] in await self?.pets.finishCurrentInstallation() }
        item.button?.target = self;item.button?.action = #selector(togglePopover)
        appearanceObservation = item.button?.observe(\.effectiveAppearance, options:[.new]) { [weak self] _,_ in
            DispatchQueue.main.async { self?.updateStatus() }
        }
        let hosting = NSHostingController(rootView:UsageView(model:model,settings:{ [weak self] in self?.showSettings() },openChallenge:{ [weak self] in self?.showChallenge() },sharePresentationChanged:{ [weak self] presenting in self?.popover.isPresentingAuxiliaryUI = presenting },contentHeightChanged:{ [weak self] height in
            self?.popover.setContentHeight(height)
        },messagePresentationChanged:{ [weak self] animated in
            self?.popover.prepareForMessageTransition(animated:animated)
        }))
        hosting.sizingOptions = []
        usageHosting = hosting
        popover.contentViewController = hosting
        popover.onClose = { [weak self] in self?.model.setPanelVisible(false) }
        subscription = model.objectWillChange.sink { [weak self] _ in DispatchQueue.main.async {
            self?.updateStatus()
        } }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        updateStatus()
        if CommandLine.arguments.contains("--ui-check") { model.useDemo() }
        else { model.start(demo:CommandLine.arguments.contains("--performance-check")) }
        if !CommandLine.arguments.contains("--ui-check"), !CommandLine.arguments.contains("--performance-check") { UpdateManager.shared.start() }
        if let version=UpdateHealth.restoredVersion(arguments:CommandLine.arguments,bundleURL:Bundle.main.bundleURL) {
            UpdateManager.shared.reportRestoredUpdate(failedVersion:version)
        }
        if CommandLine.arguments.contains("--update-work") {
            // Give the native run loop time to exercise initialization. Offline startup is healthy.
            DispatchQueue.main.asyncAfter(deadline:.now()+5) {
                guard self.item.button != nil, self.usageHosting != nil else { return }
                _ = UpdateHealth.acknowledge(arguments:CommandLine.arguments,bundleURL:Bundle.main.bundleURL,
                    version:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "")
            }
        }
        if CommandLine.arguments.contains("--performance-check") {
            let cpuStart=clock(), wallStart=ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.asyncAfter(deadline:.now()+60) {
                let cpu=Double(clock()-cpuStart)/Double(CLOCKS_PER_SEC)
                let wall=ProcessInfo.processInfo.systemUptime-wallStart
                var usage=rusage();getrusage(RUSAGE_SELF,&usage)
                print(String(format:"Synthetic idle: %.2f%% average CPU over %.1fs; peak RSS %.1f MiB",100*cpu/wall,wall,Double(usage.ru_maxrss)/1048576))
                self.model.client.stop();exit(0)
            }
        }
        if CommandLine.arguments.contains("--show-settings") {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.showSettings() }
        }
        if CommandLine.arguments.contains("--show-challenge") {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                if self.model.reminders.messagesEnabled { self.showChallenge() } else { self.showSettings() }
            }
        }
        if CommandLine.arguments.contains("--show-popover") {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.togglePopover() }
        }
        if CommandLine.arguments.contains("--ui-check") {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                self.item.button?.performClick(nil)
                DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                    fputs("Popover opened: \(self.popover.isShown)\n",stderr)
                    fputs("Status frame: \(String(describing:self.item.button?.window?.frame)); popover: \(String(describing:self.popover.contentViewController?.view.window?.frame))\n",stderr)
                    requireNativeCheck(self.popover.isShown,"Popover must open")
                    requireNativeCheck(self.settingsWindow == nil,"Status click must not create the main interface")
                    requireNativeCheck(!self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false),"Visible status panel must consume reopen")
                    requireNativeCheck(self.settingsWindow == nil && self.popover.isShown,"Reopen must leave status-only presentation intact")
                    self.showSettings()
                    fputs("Settings visible: \(self.settingsWindow?.isVisible == true)\n",stderr)
                    requireNativeCheck(self.settingsWindow?.isVisible == true,"Settings must open")
                    requireNativeCheck(NSRunningApplication.current.activationPolicy == .regular,"Settings must use foreground presentation")
                    requireNativeCheck(NSApp.applicationIconImage != nil,"Foreground presentation must provide the shipped app icon")
                    let navigationTop = self.settingsWindow!.frame.maxY
                    self.selectMainPage(.general)
                    let availableHeight = self.settingsWindow!.screen?.visibleFrame.height ?? SettingsView.height+80
                    let generalHeight = self.settingsWindow!.contentRect(forFrameRect:self.settingsWindow!.frame).height
                    requireNativeCheck(abs(generalHeight-SettingsView.fittedHeight(for:.general,availableHeight:availableHeight)) < 1,"Tabs must retain the common window height")
                    requireNativeCheck(abs(self.settingsWindow!.frame.maxY-navigationTop) < 1,"Page change must preserve the navigation top")
                    self.selectMainPage(.overview)
                    let overviewHeight = self.settingsWindow!.contentRect(forFrameRect:self.settingsWindow!.frame).height
                    requireNativeCheck(abs(overviewHeight-SettingsView.fittedHeight(for:.overview,availableHeight:availableHeight)) < 1,"Tabs must retain the preview space")
                    fputs("Page sizing passed: stable height and stationary navigation.\\n",stderr)
                    let originalWindow = self.settingsWindow
                    self.showSettings()
                    requireNativeCheck(self.settingsWindow === originalWindow,"Repeated opens must reuse the settings window")
                    requireNativeCheck(self.settingsWindow?.acceptsMouseMovedEvents == true,"Charts require continuous mouse-move delivery")
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                        fputs("Popover closed: \(!self.popover.isShown)\n",stderr)
                        requireNativeCheck(!self.popover.isShown,"Popover must close")
                        self.settingsWindow?.close()
                        requireNativeCheck(NSRunningApplication.current.activationPolicy == .accessory,"Closing settings must hide the Dock icon")
                        requireNativeCheck(self.item.button != nil,"Closing settings must preserve the status item")
                        self.item.button?.performClick(nil)
                        requireNativeCheck(self.popover.isShown && self.settingsWindow?.isVisible == false,"Status click must leave closed main window closed")
                        requireNativeCheck(!self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false))
                        requireNativeCheck(self.settingsWindow?.isVisible == false,"Status reopen must not restore the closed window")
                        self.item.button?.performClick(nil)
                        requireNativeCheck(!self.popover.isShown,"Second status click must close only the panel")
                        requireNativeCheck(!self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false),"Explicit Dock reopen is fully handled")
                        requireNativeCheck(self.settingsWindow?.isVisible == true,"Settings must reopen")
                        requireNativeCheck(NSRunningApplication.current.activationPolicy == .regular,"Reopening settings must restore the Dock icon")
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                        self.settingsWindow?.miniaturize(nil)
                        requireNativeCheck(NSRunningApplication.current.activationPolicy == .regular,"Minimized settings must keep the Dock icon")
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                        requireNativeCheck(self.settingsWindow?.isMiniaturized == true,"Minimization must finish before testing the status click")
                        self.item.button?.performClick(nil)
                        requireNativeCheck(self.popover.isShown && self.settingsWindow?.isMiniaturized == true,"Status click must not restore minimized settings")
                        requireNativeCheck(!self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false))
                        requireNativeCheck(self.settingsWindow?.isMiniaturized == true,"Status reopen must preserve minimization")
                        self.closePopover()
                        requireNativeCheck(!self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false))
                        requireNativeCheck(self.settingsWindow?.isMiniaturized == false,"Opening settings must restore a minimized window")
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                            self.settingsWindow?.performClose(nil)
                            requireNativeCheck(NSRunningApplication.current.activationPolicy == .accessory,"Window close action must hide the Dock icon")
                            self.showChallenge()
                            requireNativeCheck(self.challengeWindow?.isVisible == true,"Activity window must open")
                            let originalChallenge = self.challengeWindow
                            self.showChallenge()
                            requireNativeCheck(self.challengeWindow === originalChallenge,"Activity opens must reuse the window")
                            self.showSettings();self.settingsWindow?.close()
                            requireNativeCheck(NSRunningApplication.current.activationPolicy == .regular,"Activity window must keep the Dock icon")
                            self.showSettings();self.challengeWindow?.close()
                            requireNativeCheck(NSRunningApplication.current.activationPolicy == .regular,"Settings must keep the Dock icon")
                            self.showChallenge();self.model.reminders.setActivityMessagesEnabled(false)
                            requireNativeCheck(!self.model.challenge.enabled && self.challengeWindow?.isVisible == false,"Activity category off must close activity")
                            self.model.reminders.setActivityMessagesEnabled(true);self.showChallenge()
                            self.model.reminders.setResetMessagesEnabled(false)
                            requireNativeCheck(self.challengeWindow?.isVisible == true,"Reset category off must preserve activity")
                            self.model.reminders.setMessagesEnabled(false)
                            requireNativeCheck(!self.model.challenge.enabled && self.challengeWindow?.isVisible == false,"Disabling messages must close activity")
                            self.settingsWindow?.close()
                            requireNativeCheck(NSRunningApplication.current.activationPolicy == .accessory,"Closing both windows hides the Dock icon")
                            print("Native UI checks passed: status-only clicks, closed/minimized window preservation, explicit Dock reopen, settings, Dock visibility and minimized recovery")
                            self.model.client.stop();exit(0)
                        }
                        }
                        }
                    }
                }
            }
        }
    }
    func updateStatus() {
        let dark = item.button?.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        let key = "\(model.window?.remaining ?? -1)|\(model.window?.countdown(now:model.now) ?? "—")|\(model.credits ?? -1)|\(model.stale)|\(dark)|\(model.panelSettings.menuShowsPercentage)|\(model.panelSettings.menuBarTheme.rawValue)"
        guard key != lastStatusKey else { return }
        lastStatusKey = key
        item.button?.image = DuoDrawing.image(size:.init(width:30,height:24),window:model.window,credits:model.credits,now:model.now,menu:true,stale:model.stale,dark:dark,menuShowsPercentage:model.panelSettings.menuShowsPercentage,menuTheme:model.panelSettings.menuBarTheme)
        let remaining = model.window.map { String(format:"%.0f%%",$0.remaining) } ?? L("未知", "Unknown")
        let reset = model.window?.countdown(now:model.now) ?? "—"
        let credits = model.credits.map(String.init) ?? L("未知", "Unknown")
        item.button?.toolTip = L("ChatGPT / Codex · 剩余 \(remaining) · \(reset) 后重置 · 可用重置 \(credits) 次", "ChatGPT / Codex · \(remaining) remaining · Resets in \(reset) · \(credits) available resets") + (model.stale ? L(" · 数据待更新", " · Out of date") : "")
        item.button?.setAccessibilityLabel(item.button?.toolTip)
    }
    @objc func togglePopover() {
        if popover.isShown { closePopover() }
        else if let button = item.button {
            model.now = Date()
            model.setPanelVisible(true)
            if model.updated == nil || Date().timeIntervalSince(model.updated!) > 5 { model.refresh(includeStatistics:false) }
            // The quota panel is nonactivating: activating the whole app here
            // also brings its main windows forward on a status-item click.
            // NSStatusBarButton can be flipped: its visual bottom is then maxY.
            let below: NSRectEdge = button.isFlipped ? .maxY : .minY
            popover.show(relativeTo:button.bounds,of:button,preferredEdge:below)
        }
    }
    func closePopover() {
        popover.close()
    }
    @objc func wake() { model.refresh(includeStatistics:false);model.reminders.check(force:true);model.challenge.check(force:true);UpdateManager.shared.networkRecovered();UpdateManager.shared.check(manual:false) }
    func showSettings() {
        if settingsPage == .general { login.refresh() }
        closePopover()
        if settingsWindow == nil {
            let visible = NSScreen.main?.visibleFrame
            let height = SettingsView.fittedHeight(for:.overview,availableHeight:visible?.height ?? SettingsView.height+80)
            let width = min(SettingsView.width,visible.map { max(SettingsView.minimumSize.width,$0.width-80) } ?? SettingsView.width)
            let w = NSWindow(contentRect:NSRect(x:0,y:0,width:width,height:height),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            w.title = "CodexBuddy";w.isReleasedWhenClosed = false;w.acceptsMouseMovedEvents=true
            w.delegate = self
            w.contentMinSize = SettingsView.minimumSize
            w.contentMaxSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
            w.collectionBehavior.insert(.fullScreenNone)
            w.titlebarAppearsTransparent = true;w.titlebarSeparatorStyle = .none
            let hosting = NSHostingView(rootView:SettingsView(model:model,login:self.login,
                pageChanged:{ [weak self] page in self?.selectMainPage(page) }))
            hosting.sizingOptions = []
            hosting.autoresizingMask = [.width,.height]
            w.contentView = hosting;w.center();settingsWindow=w
        }
        model.setMainWindowVisible(true)
        if let window=settingsWindow { windowPresentation.beginShowing(window) }
        if settingsWindow?.isMiniaturized == true { settingsWindow?.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps:true);settingsWindow?.makeKeyAndOrderFront(nil)
        if let window=settingsWindow { windowPresentation.didShow(window) }
        pets.setVisible(settingsPage == .pets)
    }
    private func selectMainPage(_ page: BuddyPage) {
        settingsPage = page
        // A tab is a change of content, not a synchronous AppKit window animation.
        // Keep the user's window size and the navigation position across all pages.
    }

    func showChallenge() {
        guard model.reminders.messagesEnabled, model.challenge.enabled else { return }
        closePopover()
        if challengeWindow == nil {
            let w = NSWindow(contentRect:NSRect(origin:.zero,size:TiboChallengeView.size),
                styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            w.title = "CodexBuddy";w.isReleasedWhenClosed = false;w.delegate = self
            w.contentMinSize = TiboChallengeView.minimumSize
            let hosting = NSHostingView(rootView:TiboChallengeView(manager:model.challenge))
            hosting.sizingOptions = [];hosting.autoresizingMask = [.width,.height]
            w.contentView = hosting;w.center();challengeWindow = w
        }
        if let window=challengeWindow { windowPresentation.beginShowing(window) }
        if challengeWindow?.isMiniaturized == true { challengeWindow?.deminiaturize(nil) }
        model.challenge.setWindowVisible(true)
        NSApp.activate(ignoringOtherApps:true);challengeWindow?.makeKeyAndOrderFront(nil)
        if let window=challengeWindow { windowPresentation.didShow(window) }
    }
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === settingsWindow { pets.setVisible(false);model.setMainWindowVisible(false) }
        if window === challengeWindow { model.challenge.setWindowVisible(false) }
        windowPresentation.willClose(window)
    }
    func windowDidBecomeKey(_ notification: Notification) {
        guard let window=notification.object as? NSWindow else { return }
        windowPresentation.becameKey(window)
        if window === settingsWindow { pets.store?.mainWindowBecameKey() }
    }
    func windowDidMiniaturize(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow { pets.setVisible(false);model.setMainWindowVisible(false) }
        if let window = notification.object as? NSWindow, window === challengeWindow { model.challenge.setWindowVisible(false) }
    }
    func windowDidDeminiaturize(_ notification: Notification) {
        if let window=notification.object as? NSWindow { windowPresentation.becameKey(window) }
        if let window = notification.object as? NSWindow, window === settingsWindow { model.setMainWindowVisible(true);pets.setVisible(settingsPage == .pets) }
        if let window = notification.object as? NSWindow, window === challengeWindow { model.challenge.setWindowVisible(true) }
    }
    func windowWillUseStandardFrame(_ window:NSWindow,defaultFrame:NSRect) -> NSRect {
        guard window === settingsWindow else { return defaultFrame }
        var frame = defaultFrame
        frame.size.width = min(SettingsView.width,defaultFrame.width)
        frame.origin.x = min(max(window.frame.minX,defaultFrame.minX),defaultFrame.maxX-frame.width)
        return frame
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // A status panel owns this interaction. Do not let AppKit's default
        // reopen handling restore a closed/minimized main window behind it.
        guard !popover.isShown else { return false }
        if challengeWindow?.isVisible == true || challengeWindow?.isMiniaturized == true { showChallenge() }
        else { showSettings() }
        // The explicit window action above has fully handled a Dock/Finder reopen.
        return false
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard pets.modifyingLocalLibrary else { return .terminateNow }
        Task { await pets.finishCurrentInstallation();sender.reply(toApplicationShouldTerminate:true) }
        return .terminateLater
    }
    func applicationWillTerminate(_ notification: Notification) { model.reminders.stop();model.challenge.stop();model.client.stop() }
    func selfTest() {
        let now = Date(timeIntervalSince1970:1000)
        precondition(LimitWindow(usedPercent:32,windowDurationMins:300,resetsAt:15400).countdown(now:now) == "4h")
        precondition(LimitWindow(usedPercent:110,windowDurationMins:nil,resetsAt:900).remaining == 0)
        precondition(LimitWindow(usedPercent:0,windowDurationMins:nil,resetsAt:nil).countdown(now:now) == "—")
        let fixture = Data(#"{"rateLimits":{"primary":{"usedPercent":9,"windowDurationMins":10080,"resetsAt":1791088419}},"rateLimitsByLimitId":{},"rateLimitResetCredits":{"availableCount":2,"credits":[]}}"#.utf8)
        do { let decoded = try JSONDecoder().decode(UsageResponse.self,from:fixture);precondition(decoded.buckets.count == 1 && decoded.rateLimitResetCredits?.availableCount == 2) } catch { fatalError("Decode failed") }
        print("Model checks passed");exit(0)
    }
    func snapshot(demo: Bool = true) {
        if demo { model.useDemo() }
        let directory = CommandLine.arguments.last!
        func save(_ view: NSView,_ name: String) {
            view.layoutSubtreeIfNeeded()
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { return }
            view.cacheDisplay(in:view.bounds,to:bitmap)
            try? bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:directory).appendingPathComponent(name))
        }
        let view = NSHostingView(rootView:UsageView(model:model,settings:{}).background(Color(nsColor:.windowBackgroundColor)))
        view.appearance = NSAppearance(named:.aqua)
        view.frame = NSRect(origin:.zero,size:view.fittingSize)
        save(view,"popover.png")
        view.appearance = NSAppearance(named:.darkAqua);save(view,"popover-dark.png")
        let settings = NSHostingView(rootView:SettingsView(model:model).background(Color(nsColor:.windowBackgroundColor)));settings.frame=NSRect(origin:.zero,size:settings.fittingSize);save(settings,"settings.png")
        let icon = DuoDrawing.image(size:.init(width:300,height:240),window:model.window,credits:2,now:model.now,menu:true)
        icon.isTemplate = false
        let imageView = NSImageView(frame:NSRect(x:0,y:0,width:300,height:240));imageView.image = icon
        imageView.wantsLayer = true;imageView.layer?.backgroundColor = NSColor.white.cgColor
        save(imageView,"menu-preview.png")
        let darkIcon = DuoDrawing.image(size:.init(width:30,height:24),window:model.window,credits:2,now:model.now,menu:true,dark:true)
        let darkView = NSImageView(frame:NSRect(x:0,y:0,width:30,height:24));darkView.image = darkIcon
        darkView.wantsLayer=true;darkView.layer?.backgroundColor=NSColor(white:0.12,alpha:1).cgColor
        save(darkView,"menu-dark-actual.png")
        let iconDate = Date()
        let iconWindow = LimitWindow(usedPercent:32,windowDurationMins:300,resetsAt:iconDate.addingTimeInterval(14400).timeIntervalSince1970)
        let appIcon = NSImage(size:NSSize(width:1024,height:1024),flipped:true) { rect in
            NSColor.white.setFill();rect.fill()
            let artwork = DuoDrawing.image(size:NSSize(width:780,height:810),window:iconWindow,credits:2,now:iconDate,menu:true)
            artwork.isTemplate = false
            artwork.draw(in:NSRect(x:122,y:107,width:780,height:810))
            return true
        }
        if let data = appIcon.tiffRepresentation, let bitmap = NSBitmapImageRep(data:data) { try? bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:directory).appendingPathComponent("app-icon.png")) }
        if let data=icon.tiffRepresentation,let bitmap=NSBitmapImageRep(data:data) { try? bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:directory).appendingPathComponent("menu-icon.png")) }
        for remaining in [0.0, 1, 50, 99, 99.9, 100] {
            let fixture = LimitWindow(usedPercent:100-remaining,windowDurationMins:10080,resetsAt:model.now.addingTimeInterval(198000).timeIntervalSince1970)
            for menu in [true,false] {
                let rendered = DuoDrawing.image(size:NSSize(width:300,height:300),window:fixture,credits:2,now:model.now,menu:menu)
                let preview = NSImage(size:NSSize(width:300,height:300),flipped:true) { rect in
                    NSColor.white.setFill();rect.fill();rendered.draw(in:rect);return true
                }
                if let data=preview.tiffRepresentation, let bitmap=NSBitmapImageRep(data:data) {
                    try? bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:directory).appendingPathComponent("arc-\(remaining)-\(menu ? "menu" : "detail").png"))
                }
            }
        }
        print("Snapshots saved\(demo ? " (demo data)" : " (live data)")");model.client.stop();exit(0)
    }
}
MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.regular)
    application.mainMenu=MainWindowPresentation.mainMenu()
    application.windowsMenu=application.mainMenu?.items.last?.submenu
    let delegate = AppDelegate()
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
}
