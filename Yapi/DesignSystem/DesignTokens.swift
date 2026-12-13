import SwiftUI
import AppKit

// Design tokens for Yapi.
// Calm, low-stimulation, one accent colour, soft glass surfaces,
// no red anywhere, and Reduce Motion respected.

enum DesignTokens {
    // MARK: - Colors

    enum Colors {
        // Primary accent (calm periwinkle)
        static let accent = Color(hex: "#6B7FD7")
        static let accentLight = Color(hex: "#9AA8EA")
        static let accentDark = Color(hex: "#4B5FA7")
        static let accentGradient = LinearGradient(
            colors: [Color(hex: "#7E8FE3"), Color(hex: "#9B87E0")],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        // Neutral scale (follows light/dark mode)
        static let background = Color(nsColor: .windowBackgroundColor)
        static let surface = Color(nsColor: .controlBackgroundColor)
        static let surfaceHover = Color(nsColor: .selectedControlColor)
        static let hairline = Color.primary.opacity(0.08)

        static let textPrimary = Color(nsColor: .labelColor)
        static let textSecondary = Color(nsColor: .secondaryLabelColor)
        static let textTertiary = Color(nsColor: .tertiaryLabelColor)

        // Semantic colours. NO RED, ever (not for overdue, not for recording).
        static let success = Color(hex: "#5DBB8A")
        static let warm = Color(hex: "#E9A86A") // gentle attention, not alarm
        static let warning = warm
        static let recording = Color(hex: "#9B87E0") // calm violet instead of a red dot
        static let pastFaded = Color(nsColor: .quaternaryLabelColor)

        // Folder colours (soft, low saturation). Defaults match FolderSeed; his
        // own colours and folders come from FolderCatalog.
        static let university = Color(hex: "#7C8CE0")
        static let work = Color(hex: "#E9A86A")
        static let friends = Color(hex: "#7CC9A0")
        static let relationships = Color(hex: "#D99AB8")
        static let inbox = Color(hex: "#9A9AA3")

        static func folder(_ name: String?) -> Color {
            // No folder means Inbox, in whatever colour he gave it.
            if let seed = FolderSeed.named(name ?? FolderSeed.inboxName) { return Color(hex: seed.colorHex) }
            return inbox
        }

        static func folderIcon(_ name: String?) -> String {
            FolderSeed.named(name ?? FolderSeed.inboxName)?.iconName ?? "tray.fill"
        }
    }

    // MARK: - Typography

    enum Typography {
        static let hero = Font.system(size: 30, weight: .semibold, design: .rounded)
        static let title1 = Font.system(.title, design: .rounded, weight: .semibold)
        static let title2 = Font.system(.title2, design: .rounded, weight: .semibold)
        static let title3 = Font.system(.title3, design: .rounded, weight: .medium)
        static let body = Font.system(.body, design: .rounded)
        static let bodyBold = Font.system(.body, design: .rounded, weight: .semibold)
        static let callout = Font.system(.callout, design: .rounded)
        static let caption = Font.system(.caption, design: .rounded)
        static let captionBold = Font.system(.caption, design: .rounded, weight: .medium)
        static let timer = Font.system(size: 48, weight: .semibold, design: .rounded).monospacedDigit()
        static let captureInput = Font.system(size: 20, weight: .regular, design: .rounded)
    }

    // MARK: - Spacing

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    // MARK: - Corner Radius

    enum CornerRadius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 18
        static let xl: CGFloat = 24
    }

    // MARK: - Animation

    enum Animation {
        static var reduceMotion: Bool {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }

        static func spring(_ value: Bool = true) -> SwiftUI.Animation? {
            reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)
        }

        static func easeOut(_ duration: Double = 0.2) -> SwiftUI.Animation? {
            reduceMotion ? nil : .easeOut(duration: duration)
        }

        static var gentle: SwiftUI.Animation? {
            reduceMotion ? nil : .easeInOut(duration: 0.25)
        }
    }
}

// Helper for hex colours
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
