import AppKit
import SwiftUI

/// A full-size native menu hit area with a short display caption when needed.
/// Menu tracking, arrow keys and VoiceOver stay with NSPopUpButton.
struct BuddyChoiceMenu: NSViewRepresentable {
    struct Choice: Equatable {
        let id: String
        let title: String
        var caption: String? = nil
    }

    let choices: [Choice]
    let selectedID: String?
    let label: String
    let identifier: String
    var placeholder = ""
    let select: (String) -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> BuddyPopupButton {
        let button = BuddyPopupButton(frame: .zero, pullsDown: false)
        button.isBordered = false
        button.font = .systemFont(ofSize: 14)
        button.focusRingType = .exterior
        (button.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.target = context.coordinator
        button.action = #selector(Coordinator.choose(_:))
        return button
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BuddyPopupButton, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.frame.width, height: proposal.height ?? 34)
    }

    func updateNSView(_ button: BuddyPopupButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if coordinator.renderedChoices != choices {
            let menu = NSMenu()
            menu.autoenablesItems = false
            for choice in choices {
                let item = NSMenuItem(title: choice.title, action: nil, keyEquivalent: "")
                item.representedObject = choice.id
                menu.addItem(item)
            }
            button.menu = menu
            coordinator.renderedChoices = choices
        }
        let selected = choices.first { $0.id == selectedID } ?? choices.first
        if (button.selectedItem?.representedObject as? String) != selected?.id {
            button.select(button.itemArray.first { ($0.representedObject as? String) == selected?.id })
        }
        button.caption = selected?.caption ?? selected?.title ?? placeholder
        button.isEnabled = enabled && !choices.isEmpty
        button.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        button.setAccessibilityLabel(label)
        button.setAccessibilityValue(selected?.title ?? placeholder)
        button.setAccessibilityIdentifier(identifier)
    }

    @MainActor final class Coordinator: NSObject {
        var parent: BuddyChoiceMenu
        var renderedChoices: [Choice]?
        init(_ parent: BuddyChoiceMenu) { self.parent = parent }

        @objc func choose(_ button: BuddyPopupButton) {
            guard let id = button.selectedItem?.representedObject as? String,
                  let choice = parent.choices.first(where: { $0.id == id }) else { return }
            button.caption = choice.caption ?? choice.title
            button.setAccessibilityValue(choice.title)
            parent.select(id)
        }
    }
}

final class BuddyPopupButton: NSPopUpButton {
    var caption = "" { didSet { if caption != oldValue { needsDisplay = true } } }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 34) }
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }
    override var acceptsFirstResponder: Bool { isEnabled }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
    }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
        NSColor(isHighlighted ? BuddyPalette.hover : BuddyPalette.inset).setFill()
        path.fill()
        NSColor(BuddyPalette.controlEdge).withAlphaComponent(isEnabled ? 0.75 : 0.44).setStroke()
        path.stroke()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor(BuddyPalette.ink).withAlphaComponent(isEnabled ? 1 : 0.5),
            .paragraphStyle: paragraph
        ]
        let height = (caption as NSString).size(withAttributes: attributes).height
        (caption as NSString).draw(in: NSRect(x: 12, y: (bounds.height - height) / 2,
            width: max(0, bounds.width - 39), height: height), withAttributes: attributes)
        let arrow = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))?
            .withSymbolConfiguration(.init(paletteColors: [NSColor(BuddyPalette.secondary)]))
        arrow?.draw(in: NSRect(x: bounds.maxX - 21, y: bounds.midY - 3.25, width: 10, height: 6.5),
                    from: .zero, operation: .sourceOver, fraction: isEnabled ? 1 : 0.4,
                    respectFlipped: true, hints: nil)
    }
}
