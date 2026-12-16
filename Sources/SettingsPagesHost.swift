import AppKit
import SwiftUI
import QuartzCore

typealias SettingsPagesHost = RetainedPages<BuddyPage>

/// A page is constructed on its first visit. The offscreen native hosts retain
/// their scroll position, focus and selection without participating in layout.
struct RetainedPages<Page: Hashable>: NSViewRepresentable {
    let page: Page
    var transitionOrder: [Page] = []
    var slideOnChange = false
    var keepMounted: Page?
    let content: (Page) -> AnyView
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        if !transitionOrder.isEmpty {
            view.wantsLayer = true
            view.layer?.masksToBounds = true
        }
        return view
    }

    func updateNSView(_ container: NSView, context: Context) {
        let animate = slideOnChange && !reduceMotion && NSApp.currentEvent?.type != .keyDown
        context.coordinator.show(page, in: container, order:animate ? transitionOrder : [], keepMounted:keepMounted, content:content)
    }

    @MainActor final class Coordinator {
        private var hosts: [Page: NSHostingView<AnyView>] = [:]
        private(set) var page: Page?

        func show(_ next: Page, in container: NSView, order: [Page] = [], keepMounted: Page? = nil, content: (Page) -> AnyView) {
            guard next != page else { return }
            if let page {
                hosts[page]?.layer?.removeAnimation(forKey:"sidebarSlide")
                if page == keepMounted {
                    hosts[page]?.isHidden = true
                    hosts[page]?.autoresizingMask = []
                } else {
                    hosts[page]?.removeFromSuperview()
                }
            }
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
            if host.superview !== container { container.addSubview(host) }
            else {
                host.autoresizingMask = [.width, .height]
                host.isHidden = false
            }
            // Only move the new presentation layer. Layout and hit testing stay
            // anchored, and the previous page never needs to stay on screen.
            if let page, let from = order.firstIndex(of:page), let to = order.firstIndex(of:next),
               container.window != nil, let layer = host.layer {
                let slide = CABasicAnimation(keyPath:"position.y")
                slide.isAdditive = true
                slide.fromValue = (to > from) == container.isFlipped ? 14 : -14
                slide.toValue = 0
                slide.timingFunction = CAMediaTimingFunction(name:.easeOut)
                slide.duration = 0.18
                layer.add(slide,forKey:"sidebarSlide")
            }
            page = next
        }
    }
}
