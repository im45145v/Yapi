import SwiftUI

// Design tokens for Yapi
// Calm, low-stimulation, one accent color, respects Reduce Motion

enum DesignTokens {
    // MARK: - Colors
    
    enum Colors {
        // Primary accent (calm blue)
        static let accent = Color(hex: "#6B7FD7")
        static let accentLight = Color(hex: "#8B9FE7")
        static let accentDark = Color(hex: "#4B5FA7")
        
        // Neutral scale
        static let background = Color(nsColor: .windowBackgroundColor)
        static let surface = Color(nsColor: .controlBackgroundColor)
        static let surfaceHover = Color(nsColor: .selectedControlColor)
        
        static let textPrimary = Color(nsColor: .labelColor)
        static let textSecondary = Color(nsColor: .secondaryLabelColor)
        static let textTertiary = Color(nsColor: .tertiaryLabelColor)
        
        // Semantic colors (NO RED for overdue!)
        static let success = Color(hex: "#6FCF97") // Green
        static let warning = Color(hex: "#F2994A") // Orange (not red)
        static let pastFaded = Color(nsColor: .quaternaryLabelColor)
        
        // Folder colors (soft, low saturation)
        static let university = Color(hex: "#6B7FD7")
        static let work = Color(hex: "#F2994A")
        static let friends = Color(hex: "#6FCF97")
        static let relationships = Color(hex: "#EB5757")
        static let inbox = Color(hex: "#828282")
    }
    
    // MARK: - Typography
    
    enum Typography {
        static let title1 = Font.system(.title, design: .rounded, weight: .semibold)
        static let title2 = Font.system(.title2, design: .rounded, weight: .semibold)
        static let title3 = Font.system(.title3, design: .rounded, weight: .medium)
        static let body = Font.system(.body, design: .rounded)
        static let bodyBold = Font.system(.body, design: .rounded, weight: .semibold)
        static let caption = Font.system(.caption, design: .rounded)
        static let captionBold = Font.system(.caption, design: .rounded, weight: .medium)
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
        static let sm: CGFloat = 6
        static let md: CGFloat = 10
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }
    
    // MARK: - Animation
    
    enum Animation {
        // Respect Reduce Motion
        static func spring(_ value: Bool = true) -> SwiftUI.Animation? {
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                return nil
            }
            return .spring(response: 0.3, dampingFraction: 0.7)
        }
        
        static func easeOut(_ duration: Double = 0.2) -> SwiftUI.Animation? {
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                return nil
            }
            return .easeOut(duration: duration)
        }
    }
}

// Helper for hex colors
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
