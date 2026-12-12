import AppKit
import SwiftUI

typealias SettingsPagesHost = RetainedPages<BuddyPage>

/// A page is constructed on its first visit. The offscreen native hosts retain
/// their scroll position, focus and selection without participating in layout.
struct RetainedPages<Page: Hashable>: NSViewRepresentable {
    let page: Page
    let content: (Page) -> AnyView

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ container: NSView, context: Context) {
        context.coordinator.show(page, in: container, content: content)
    }

    @MainActor final class Coordinator {
        private var hosts: [Page: NSHostingView<AnyView>] = [:]
        private(set) var page: Page?

        func show(_ next: Page, in container: NSView, content: (Page) -> AnyView) {
            guard next != page else { return }
            if let page { hosts[page]?.removeFromSuperview() }
            let host: NSHostingView<AnyView>
            if let cached = hosts[next] {
                host = cached
            } else {
                host = NSHostingView(rootView: AnyView(content(next).buddyInterface()))
                host.sizingOptions = []
                host.autoresizingMask = [.width, .height]
                hosts[next] = host
            }
            host.frame = container.bounds
            container.addSubview(host)
            page = next
        }
    }
}
