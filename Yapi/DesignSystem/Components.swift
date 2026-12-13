import SwiftUI

// Shared, glossy-but-calm building blocks.

// MARK: - Glass card

struct GlassCard: ViewModifier {
    var radius: CGFloat = DesignTokens.CornerRadius.lg
    var padding: CGFloat = DesignTokens.Spacing.md

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.06), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func glassCard(radius: CGFloat = DesignTokens.CornerRadius.lg, padding: CGFloat = DesignTokens.Spacing.md) -> some View {
        modifier(GlassCard(radius: radius, padding: padding))
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.Typography.bodyBold)
            .foregroundStyle(.white)
            .padding(.vertical, 10)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .frame(maxWidth: .infinity)
            .background(DesignTokens.Colors.accentGradient, in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !DesignTokens.Animation.reduceMotion ? 0.98 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var tint: Color = DesignTokens.Colors.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.Typography.callout)
            .foregroundStyle(tint)
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .background(tint.opacity(configuration.isPressed ? 0.22 : 0.12), in: Capsule())
    }
}

// MARK: - Chips

struct ChipView: View {
    let text: String
    let icon: String
    var color: Color = DesignTokens.Colors.accent
    var onRemove: (() -> Void)? = nil
    /// Smaller pill for the compact capture bar.
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 3 : 5) {
            Image(systemName: icon)
                .font(.system(size: compact ? 8 : 10, weight: .semibold))
                .accessibilityHidden(true)
            Text(text)
                .font(compact ? .system(size: 10.5, weight: .medium, design: .rounded) : DesignTokens.Typography.captionBold)
                .lineLimit(1)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.chipRemove)
            }
        }
        .padding(.horizontal, compact ? 7 : 10)
        .padding(.vertical, compact ? 2.5 : 5)
        .background(color.opacity(0.16), in: Capsule())
        .foregroundStyle(color)
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(DesignTokens.Typography.captionBold)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Empty state

struct CalmEmptyState: View {
    let icon: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(DesignTokens.Colors.accentGradient)
                .accessibilityHidden(true)
            Text(title)
                .font(DesignTokens.Typography.bodyBold)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
            if let message {
                Text(message)
                    .font(DesignTokens.Typography.callout)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DesignTokens.Spacing.xl)
    }
}

// MARK: - Soft background

struct CalmBackground: View {
    var body: some View {
        ZStack {
            DesignTokens.Colors.background
            LinearGradient(
                colors: [DesignTokens.Colors.accent.opacity(0.08), .clear, DesignTokens.Colors.relationships.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Flow layout for chips

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(in: proposal.replacingUnspecifiedDimensions().width, subviews: subviews, spacing: spacing)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(in: bounds.width, subviews: subviews, spacing: spacing)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + result.positions[index].x, y: bounds.minY + result.positions[index].y),
                proposal: .unspecified
            )
        }
    }

    struct FlowResult {
        var size: CGSize = .zero
        var positions: [CGPoint] = []

        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var x: CGFloat = 0
            var y: CGFloat = 0
            var lineHeight: CGFloat = 0
            var widest: CGFloat = 0
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                if x + size.width > maxWidth && x > 0 {
                    x = 0
                    y += lineHeight + spacing
                    lineHeight = 0
                }
                positions.append(CGPoint(x: x, y: y))
                x += size.width + spacing
                widest = max(widest, x - spacing)
                lineHeight = max(lineHeight, size.height)
            }
            size = CGSize(width: min(maxWidth, widest), height: y + lineHeight)
        }
    }
}
