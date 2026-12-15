import AppKit
import SwiftUI
import QuartzCore
import ImageIO
import UniformTypeIdentifiers

enum UsageShareMotion {
    static let fadeDuration = 0.16
    static let modeCueDuration: UInt64 = 850_000_000
    // Core Animation stores CATransition under this key.
    static let symbolFadeKey = "transition"
}

struct UsageShareImage {
    let image: NSImage
    let png: Data
    func copy(to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        return pasteboard.writeObjects([image]) && pasteboard.setData(png,forType:.png)
    }
    func save(to url: URL) throws { try png.write(to:url,options:.atomic) }
    @MainActor func activityItem(filename:String,title:String = DailyUsageChart.title) -> NSPreviewRepresentingActivityItem {
        let provider = NSItemProvider(item:png as NSData,typeIdentifier:UTType.png.identifier)
        provider.suggestedName = filename
        // Supply explicit share-sheet metadata; an unannotated provider can
        // otherwise receive the system's generic source icon as its preview.
        return NSPreviewRepresentingActivityItem(item:provider,title:title,image:image,icon:image)
    }
}

@MainActor enum UsageImageExporter {
    static func render(statistics:UsageStatistics,days:Int,now:Date,dark:Bool,logo:NSImage? = nil) -> UsageShareImage? {
        let view = VStack(spacing:16) {
            DailyUsageChart(statistics:statistics,refreshing:false,now:now,days:days,exporting:true,
                exportLogo:logo ?? BuddyBrand.shareLogo(dark:dark))
            UsageStatisticsRow(statistics:statistics)
        }
        return render(view,dark:dark)
    }

    static func renderQuota(_ summary:UsageQuotaSummary,title:String,dark:Bool) -> UsageShareImage? {
        guard summary.window != nil else { return nil }
        let view = VStack(spacing:14) {
            Text(title).font(.system(size:16,weight:.semibold))
                .lineLimit(2).truncationMode(.middle)
                .frame(maxWidth:.infinity,minHeight:UsageShareButton.side,alignment:.leading)
            summary
        }.font(.system(size:13))
        return render(view,dark:dark)
    }

    private static func render(_ content: some View,dark:Bool) -> UsageShareImage? {
        let view = content.padding(20).frame(width:380)
            .foregroundStyle(BuddyPalette.ink)
            .background(BuddyPalette.surface)
            .environment(\.colorScheme,dark ? .dark : .light)
        let renderer = ImageRenderer(content:view)
        renderer.scale = 2;renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(width:380,height:nil)
        guard let cgImage = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data,UTType.png.identifier as CFString,1,nil) else { return nil }
        CGImageDestinationAddImage(destination,cgImage,nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        let image = NSImage(cgImage:cgImage,size:NSSize(width:CGFloat(cgImage.width)/2,height:CGFloat(cgImage.height)/2))
        guard let png = removingTextMetadata(data as Data) else { return nil }
        return UsageShareImage(image:image,png:png)
    }
    private static func removingTextMetadata(_ data:Data) -> Data? {
        guard data.count >= 8 else { return nil }
        var clean = Data(data.prefix(8)),offset = 8
        while offset+12 <= data.count {
            let count = data[offset..<offset+4].reduce(0) { ($0<<8)|Int($1) }
            let end = offset+count+12
            guard end <= data.count else { return nil }
            let type = String(data:data[offset+4..<offset+8],encoding:.ascii)
            if !["eXIf","tEXt","zTXt","iTXt"].contains(type) { clean.append(data[offset..<end]) }
            offset = end
        }
        return offset == data.count ? clean : nil
    }
    static func filename(now:Date,days:Int) -> String {
        "Codex-Buddy-usage-\(fileDate(now))-\(days)d.png"
    }
    static func quotaFilename(now:Date,weekly:Bool) -> String {
        "Codex-Buddy-\(weekly ? "weekly-limit" : "quota")-\(fileDate(now)).png"
    }
    private static func fileDate(_ now:Date) -> String {
        let formatter = DateFormatter();formatter.locale = Locale(identifier:"en_US_POSIX")
        formatter.calendar = Calendar(identifier:.gregorian);formatter.timeZone = .autoupdatingCurrent;formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from:now)
    }
}

@MainActor final class UsageShareControl: NSButton {
    private enum Feedback {
        case quickCopyEnabled, copied
    }

    private var quickCopy: Bool?
    private var tracksHover = true
    private var reduceMotion = false
    private var hovered = false
    private var feedback: Feedback?
    private var tracking: NSTrackingArea?
    private var feedbackTask: Task<Void,Never>?
    private var displayedSymbol: String?

    // Keep the AppKit tracking area inside the same square as the SwiftUI anchor.
    override var alignmentRectInsets: NSEdgeInsets { .init() }

    var symbolName: String {
        guard quickCopy == true && isEnabled else { return "square.and.arrow.up" }
        if feedback == .copied { return "checkmark" }
        return hovered || feedback == .quickCopyEnabled ? "doc.on.doc" : "square.and.arrow.up"
    }

    func configure(quickCopy: Bool, enabled: Bool, tracksHover: Bool = true, reduceMotion: Bool = false) {
        let justEnabled = self.quickCopy == false && quickCopy
        self.quickCopy = quickCopy
        self.tracksHover = tracksHover
        self.reduceMotion = reduceMotion
        if reduceMotion { layer?.removeAnimation(forKey:UsageShareMotion.symbolFadeKey) }
        isEnabled = enabled
        if hovered { syncHover() }
        if !quickCopy || !enabled { clearFeedback() }
        if justEnabled && enabled && (!tracksHover || window?.isVisible == true) {
            showFeedback(.quickCopyEnabled)
        }
        // The share picker presents on mouseDown. Copy waits for a complete click.
        sendAction(on:quickCopy ? .leftMouseUp : .leftMouseDown)
        updateImage()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if tracking == nil {
            let area = NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited,.enabledDuringMouseDrag],
                owner:self,userInfo:nil)
            addTrackingArea(area)
            tracking = area
        }
        syncHover()
    }

    private func syncHover() {
        guard tracksHover, quickCopy == true, isEnabled, let window, window.isVisible,
              !isHiddenOrHasHiddenAncestor, !visibleRect.isEmpty else {
            if hovered { setHovered(false) }
            return
        }
        let inside = visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream,from:nil))
        if hovered != inside { setHovered(inside) }
    }

    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with:event);syncHover() }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with:event);setHovered(false) }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let window {
            NotificationCenter.default.removeObserver(self,name:QuotaPanel.didDismiss,object:window)
        }
        super.viewWillMove(toWindow:newWindow)
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            NotificationCenter.default.addObserver(self,selector:#selector(panelDidDismiss(_:)),
                name:QuotaPanel.didDismiss,object:window)
        }
        resetInteraction()
    }

    // QuotaPanel uses orderOut and reuses its document view. A close does
    // not necessarily detach this button or deliver a mouseExited event.
    @objc private func panelDidDismiss(_ notification: Notification) { resetInteraction() }

    private func resetInteraction() {
        hovered = false
        clearFeedback()
        updateImage()
        layer?.removeAnimation(forKey:UsageShareMotion.symbolFadeKey)
    }

    func setHovered(_ hovered: Bool) {
        self.hovered = tracksHover && quickCopy == true && isEnabled && hovered
        if !self.hovered && feedback == .copied { clearFeedback() }
        updateImage()
    }

    private func clearFeedback() {
        feedbackTask?.cancel()
        feedbackTask = nil
        feedback = nil
    }

    func showCopied() {
        showFeedback(.copied)
        NSAccessibility.post(element:self,notification:.announcementRequested,userInfo:[
            .announcement:L("图片已复制", "Image copied"), .priority:NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    private func showFeedback(_ value: Feedback) {
        feedbackTask?.cancel()
        feedback = value
        updateImage()
        let duration: UInt64 = value == .copied ? 1_400_000_000 : UsageShareMotion.modeCueDuration
        feedbackTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds:duration) }
            catch { return }
            guard let self else { return }
            self.feedbackTask = nil
            self.feedback = nil
            self.updateImage()
        }
    }

    private func updateImage() {
        let tint: NSColor? = feedback == .quickCopyEnabled ? .controlAccentColor : nil
        let symbol = symbolName
        let imageChanged = symbol != displayedSymbol || image == nil
        guard imageChanged || contentTintColor != tint else { return }
        if displayedSymbol != nil, window != nil, !reduceMotion {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = UsageShareMotion.fadeDuration
            fade.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            layer?.add(fade,forKey:UsageShareMotion.symbolFadeKey)
        }
        contentTintColor = tint
        if imageChanged {
            let icon = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            image = icon ?? NSImage(named:NSImage.shareTemplateName)
            displayedSymbol = icon == nil ? nil : symbol
        }
    }
}

struct UsageShareButton: NSViewRepresentable {
    static let side: CGFloat = 20

    enum Content {
        case daily(statistics: UsageStatistics?, days: Int)
        case quota(UsageQuotaSummary,title:String)

        var available: Bool {
            switch self {
            case let .daily(statistics,_): return statistics != nil
            case let .quota(summary,_): return summary.window != nil
            }
        }
        var title: String {
            switch self {
            case .daily: return DailyUsageChart.title
            case let .quota(_,title): return title
            }
        }
        @MainActor func render(now: Date, dark: Bool) -> UsageShareImage? {
            switch self {
            case let .daily(statistics, days):
                return statistics.flatMap { UsageImageExporter.render(statistics:$0,days:days,now:now,dark:dark) }
            case let .quota(summary,title):
                return UsageImageExporter.renderQuota(summary,title:title,dark:dark)
            }
        }
        @MainActor func filename(now: Date) -> String {
            switch self {
            case let .daily(_, days): return UsageImageExporter.filename(now:now,days:days)
            case let .quota(summary,_): return UsageImageExporter.quotaFilename(now:now,weekly:summary.window?.isWeekly == true)
            }
        }
    }

    var content: Content
    var now: Date
    var dark: Bool
    var quickCopy = false
    var presentationChanged: (Bool) -> Void = { _ in }
    var copyImage: (UsageShareImage) -> Bool = { $0.copy() }
    @Environment(\.usagePreviewEnabled) private var isPreview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:UsageShareControl,context:Context) -> CGSize? {
        CGSize(width:Self.side,height:Self.side)
    }
    func makeNSView(context:Context) -> UsageShareControl {
        let button = UsageShareControl(frame:.zero)
        button.target = context.coordinator;button.action = #selector(Coordinator.share(_:))
        button.title = ""
        button.isBordered = false;button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.bezelStyle = .regularSquare
        button.wantsLayer = true
        context.coordinator.button = button
        return button
    }
    func updateNSView(_ button:UsageShareControl,context:Context) {
        context.coordinator.parent = self
        button.configure(quickCopy:quickCopy,enabled:content.available,tracksHover:!isPreview,reduceMotion:reduceMotion)
        let title = content.title
        let label = quickCopy ? L("复制\(title)图片", "Copy \(title) image") : L("分享\(title)图片", "Share \(title) image")
        let hint: String
        if case .quota = content, !content.available {
            hint = L("暂无额度数据", "Quota unavailable")
        } else {
            hint = label
        }
        button.toolTip = hint
        button.setAccessibilityLabel(hint)
    }
    @MainActor final class Coordinator: NSObject, @preconcurrency NSSharingServicePickerDelegate, NSSharingServiceDelegate {
        var parent: UsageShareButton
        weak var button: NSButton?
        private var picker: NSSharingServicePicker?
        private var payload: UsageShareImage?
        private var exportFilename = ""
        private var saveService: NSSharingService?
        private var copyService: NSSharingService?
        private var presenting = false
        init(_ parent:UsageShareButton) { self.parent = parent }
        @objc func share(_ button:UsageShareControl) {
            guard !presenting,parent.content.available else { return }
            guard let payload = parent.content.render(now:parent.now,dark:parent.dark) else {
                showError(L("无法生成用量图片，请稍后重试。", "Could not create the usage image. Please try again."));return
            }
            if parent.quickCopy {
                if parent.copyImage(payload) { button.showCopied() }
                else { showError(L("无法复制图片，请重试。", "Could not copy the image. Please try again.")) }
                return
            }
            self.payload = payload;exportFilename = parent.content.filename(now:parent.now)
            presenting = true;parent.presentationChanged(true)
            let preview = payload.activityItem(filename:exportFilename,title:parent.content.title)
            let picker = NSSharingServicePicker(items:[preview]);picker.delegate = self;self.picker = picker
            picker.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        }
        func sharingServicePicker(_ sharingServicePicker:NSSharingServicePicker,sharingServicesForItems items:[Any],proposedSharingServices:[NSSharingService]) -> [NSSharingService] {
            if saveService == nil || copyService == nil,let payload {
                let filename = exportFilename
                saveService = NSSharingService(title:L("保存图片…", "Save image…"),image:NSImage(systemSymbolName:"square.and.arrow.down",accessibilityDescription:nil)!,alternateImage:nil) { [weak self] in
                    DispatchQueue.main.async { self?.save(payload,filename:filename) }
                }
                copyService = NSSharingService(title:L("复制图片", "Copy image"),image:NSImage(systemSymbolName:"doc.on.doc",accessibilityDescription:nil)!,alternateImage:nil) { [weak self] in
                    guard let self else { return }
                    if !self.parent.copyImage(payload) { self.showError(L("无法复制图片，请重试。", "Could not copy the image. Please try again.")) }
                    else { self.finish() }
                }
            }
            // Keep one explicit image-copy action in the native service list.
            let copyTitles: Set<String> = ["Copy","拷贝","复制","拷貝","複製"]
            return [saveService,copyService].compactMap { $0 }+proposedSharingServices.filter { !copyTitles.contains($0.title) }
        }
        func sharingServicePicker(_ sharingServicePicker:NSSharingServicePicker,delegateFor sharingService:NSSharingService) -> NSSharingServiceDelegate? {
            sharingService === saveService || sharingService === copyService ? nil : self
        }
        func sharingServicePicker(_ sharingServicePicker:NSSharingServicePicker,didChoose service:NSSharingService?) {
            if service == nil { finish() }
        }
        func sharingService(_ sharingService:NSSharingService,didShareItems items:[Any]) { finish() }
        func sharingService(_ sharingService:NSSharingService,didFailToShareItems items:[Any],error:Error) { finish() }
        private func save(_ payload:UsageShareImage,filename:String) {
            presenting = true;parent.presentationChanged(true)
            let panel = NSSavePanel();panel.allowedContentTypes = [.png];panel.canCreateDirectories = true
            panel.nameFieldStringValue = filename
            let completion: (NSApplication.ModalResponse) -> Void = { [weak self] response in
                guard let self else { return }
                if response == .OK,let url = panel.url {
                    do { try payload.save(to:url) }
                    catch { self.showError(L("无法保存图片，请选择其他位置重试。", "Could not save the image. Please try another location."));return }
                }
                self.finish()
            }
            if let window = button?.window,window.isVisible { panel.beginSheetModal(for:window,completionHandler:completion) }
            else { panel.begin(completionHandler:completion) }
        }
        private func showError(_ message:String) {
            presenting = true;parent.presentationChanged(true)
            let alert = NSAlert();alert.messageText = message;alert.addButton(withTitle:L("好", "OK"))
            if let window = button?.window { alert.beginSheetModal(for:window) { [weak self] _ in self?.finish() } }
            else { alert.runModal();finish() }
        }
        private func finish() {
            guard presenting else { return }
            presenting = false;parent.presentationChanged(false)
            picker = nil;payload = nil;saveService = nil;copyService = nil
        }
    }
}
