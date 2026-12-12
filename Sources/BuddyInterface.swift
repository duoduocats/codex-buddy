import AppKit
import SwiftUI

extension BuddyAppearance {
    var nativeAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    var title: String {
        switch self {
        case .system: return L("跟随系统", "System")
        case .light: return L("浅色", "Light")
        case .dark: return L("深色", "Dark")
        }
    }
}

// Dynamic colors also resolve inside independently hosted AppKit pages and sheets.
enum BuddyPalette {
    private static func pair(_ light: Int, _ dark: Int) -> Color {
        let color = NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        return Color(nsColor: color)
    }

    static let canvas = pair(0xF2F5FA, 0x12151D)
    static let navigation = pair(0xFAFBFE, 0x181C26)
    static let surface = pair(0xFFFFFF, 0x1D222E)
    static let raised = pair(0xFFFFFF, 0x282F3E)
    static let inset = pair(0xF3F6FB, 0x262D3B)
    static let ink = pair(0x172239, 0xF0F4FD)
    static let secondary = pair(0x52617A, 0xB4C0D4)
    static let muted = pair(0x61718B, 0xA1B0C7)
    static let hairline = pair(0xDFE6EF, 0x343D50)
    static let controlEdge = pair(0x8292AB, 0x71819C)
    static let hover = pair(0xEDF2FB, 0x2B3446)
    static let selection = pair(0xE2ECFF, 0x253D64)
    static let accent = pair(0x1858CE, 0x84B6FF)
    static let solid = pair(0x215CDC, 0x265FDA)
    static let highlight = pair(0x224ECB, 0x214AB3)
    static let positive = pair(0x097662, 0x50D6B2)
    static let scenario = pair(0xB65409, 0xFFB05F)
    static let warningFill = pair(0xFFF2DF, 0x432F20)
    static let destructive = pair(0xB83447, 0xFF8F9D)
    static let shadow = pair(0x263C69, 0x000000)
    static let chartGrid = pair(0xDCE4EF, 0x3B4559)
    static let history = pair(0x4C5F78, 0xBCCADC)
    static let line = pair(0x2466DB, 0x81B7FF)
}

enum BuddyLayout {
    static let pageInset: CGFloat = 24
    static let sectionGap: CGFloat = 16
    static let radius: CGFloat = 16
    static let fieldRadius: CGFloat = 9
    static let sectionTitle = Font.system(size: 18, weight: .semibold)
    static let caption = Font.system(size: 13, weight: .medium)
    static let number = Font.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit()
}

private struct BuddySurface: ViewModifier {
    let radius: CGFloat
    let fill: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            shape.fill(fill)
                .shadow(color: BuddyPalette.shadow.opacity(scheme == .dark ? 0.13 : 0.045), radius: 5, y: 2)
        }.overlay {
            shape.strokeBorder(contrast == .increased ? BuddyPalette.controlEdge : BuddyPalette.hairline, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    func buddyInterface() -> some View {
        font(.system(size: 13)).controlSize(.regular)
            .foregroundStyle(BuddyPalette.ink).tint(BuddyPalette.accent)
    }

    func buddySurface(radius: CGFloat = BuddyLayout.radius, fill: Color = BuddyPalette.surface) -> some View {
        modifier(BuddySurface(radius: radius, fill: fill))
    }

    func buddyField(focused: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: BuddyLayout.fieldRadius, style: .continuous)
        return background(BuddyPalette.inset, in: shape).overlay {
            shape.strokeBorder(focused ? BuddyPalette.accent : BuddyPalette.controlEdge.opacity(0.72),
                               lineWidth: focused ? 2 : 1)
                .allowsHitTesting(false)
        }
    }
}

struct BuddySectionTitle: View {
    let title: String
    let symbol: String
    var color = BuddyPalette.accent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color).frame(width: 30, height: 30)
                .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            Text(title).font(BuddyLayout.sectionTitle).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// One bottom rail keeps the glass gesture and keyboard behavior shared by
/// the usage and pets workspaces, including in compact windows.
struct BuddyPageRail: View {
    let items: [BuddyNavigationItem]
    @Binding var selection: String
    let prefix: String
    let title: String
    var onSelect: (String) -> Void = { _ in }

    var body: some View {
        BuddyBottomNavigation(items: items, selection: $selection,
            accessibilityPrefix: prefix, accessibilityLabel: title, onSelect: onSelect)
            .frame(width: items.count == 2 ? 344 : 528, height: 60)
            .padding(.top, 8).padding(.bottom, 14)
            .frame(maxWidth: .infinity)
    }
}
