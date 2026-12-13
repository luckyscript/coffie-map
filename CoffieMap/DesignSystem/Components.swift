import SwiftUI

// MARK: - Editorial Card Modifier
struct CoffeeCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = CoffeeTheme.cardCornerRadius

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(CoffeeTheme.surface)
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(CoffeeTheme.borderSubtle.opacity(0.7), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func coffeeCard(padding: CGFloat = 16, cornerRadius: CGFloat = CoffeeTheme.cardCornerRadius) -> some View {
        modifier(CoffeeCardModifier(padding: padding, cornerRadius: cornerRadius))
    }
}

// MARK: - Interactive 0.5-Step Star Rating
struct InteractiveStarRating: View {
    @Binding var rating: Double
    var starSize: CGFloat = 28
    var spacing: CGFloat = 8

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(1...5, id: \.self) { index in
                Image(systemName: symbolName(for: index))
                    .font(.system(size: starSize, weight: .semibold))
                    .foregroundStyle(rating >= Double(index) - 0.5 ? CoffeeTheme.caramel : CoffeeTheme.borderSubtle)
                    .scaleEffect(rating == Double(index) || rating == Double(index) - 0.5 ? 1.08 : 1.0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.65), value: rating)
                    .onTapGesture {
                        let target = Double(index)
                        let next: Double = (rating == target) ? max(0.5, target - 0.5) : target
                        updateRating(to: next)
                    }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let totalWidth = (starSize * 5) + (spacing * 4)
                    let fraction = max(0.05, min(1.0, value.location.x / totalWidth))
                    let raw = (fraction * 10.0).rounded() / 2.0
                    let clamped = max(0.5, min(5.0, raw))
                    if clamped != rating {
                        updateRating(to: clamped)
                    }
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("整体评分")
        .accessibilityValue(String(format: "%.1f 星", rating))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: updateRating(to: min(5.0, rating + 0.5))
            case .decrement: updateRating(to: max(0.5, rating - 0.5))
            @unknown default: break
            }
        }
    }

    private func symbolName(for index: Int) -> String {
        if rating >= Double(index) {
            return "star.fill"
        } else if rating >= Double(index) - 0.5 {
            return "star.leadinghalf.filled"
        } else {
            return "star"
        }
    }

    private func updateRating(to newValue: Double) {
        rating = newValue
        HapticsManager.shared.selection()
    }
}

// MARK: - Compact Read-Only Score Pill
struct ScoreBadgePill: View {
    let score: Double
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "star.fill")
                .font(.system(size: compact ? 9 : 11, weight: .bold))
                .foregroundStyle(CoffeeTheme.caramel)
            Text(String(format: "%.1f", score))
                .font(.system(size: compact ? 10 : 12, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(CoffeeTheme.textPrimary)
        }
        .padding(.horizontal, compact ? 5 : 8)
        .padding(.vertical, compact ? 2 : 4)
        .background(CoffeeTheme.surface.opacity(0.95))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.6)
        )
    }
}

// MARK: - Tag & Filter Capsule Chip
struct SpecialtyChipView: View {
    let title: String
    var sfSymbol: String? = nil
    var isSelected: Bool = false
    var accentColor: Color = CoffeeTheme.roastAccent
    var action: (() -> Void)? = nil

    var body: some View {
        let label = HStack(spacing: 4) {
            if let sfSymbol {
                Image(systemName: sfSymbol)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .foregroundStyle(isSelected ? Color.white : CoffeeTheme.textPrimary)
        .background(isSelected ? accentColor : CoffeeTheme.surfaceSecondary)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(isSelected ? accentColor : CoffeeTheme.borderSubtle.opacity(0.6), lineWidth: 0.6)
        )

        if let action {
            Button {
                HapticsManager.shared.lightTap()
                action()
            } label: {
                label
            }
            .buttonStyle(.plain)
        } else {
            label
        }
    }
}

// MARK: - Flavor Colored Chip
struct FlavorChipView: View {
    let flavor: FlavorNote
    var isSelected: Bool = false
    var compact: Bool = false
    var action: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let chipColor = flavor.family.color
        let bgOpacity = isSelected ? 1.0 : (colorScheme == .dark ? 0.22 : 0.12)
        let fgColor: Color = isSelected ? .white : (colorScheme == .dark ? chipColor.opacity(0.95) : chipColor)

        let view = HStack(spacing: 4) {
            Circle()
                .fill(isSelected ? Color.white.opacity(0.85) : chipColor)
                .frame(width: compact ? 5 : 6, height: compact ? 5 : 6)
            Text(flavor.displayName)
                .font(.system(size: compact ? 11 : 12, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 4 : 6)
        .foregroundStyle(fgColor)
        .background(chipColor.opacity(bgOpacity))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(chipColor.opacity(isSelected ? 0 : 0.35), lineWidth: 0.6)
        )

        if let action {
            Button {
                HapticsManager.shared.lightTap()
                action()
            } label: {
                view
            }
            .buttonStyle(.plain)
        } else {
            view
        }
    }
}

// MARK: - 5-Level Roast Selector
struct RoastLevelPicker: View {
    @Binding var roastLevel: Int?

    private let labels = ["极浅", "浅烘", "中烘", "中深", "深烘"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...5, id: \.self) { level in
                let selected = roastLevel == level
                Button {
                    HapticsManager.shared.selection()
                    roastLevel = selected ? nil : level
                } label: {
                    VStack(spacing: 5) {
                        Circle()
                            .fill(CoffeeTheme.roastColor(for: level))
                            .frame(width: selected ? 26 : 20, height: selected ? 26 : 20)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: selected ? 2.5 : 0)
                            )
                            .shadow(color: CoffeeTheme.roastColor(for: level).opacity(selected ? 0.45 : 0), radius: 4, y: 2)
                        Text(labels[level - 1])
                            .font(.system(size: 11, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? CoffeeTheme.textPrimary : CoffeeTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(selected ? CoffeeTheme.surfaceSecondary : Color.clear)
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Warm Editorial Empty State
struct CoffeeEmptyStateView: View {
    let sfSymbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(CoffeeTheme.surfaceSecondary)
                    .frame(width: 68, height: 68)
                Image(systemName: sfSymbol)
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(CoffeeTheme.roastAccent)
            }
            Text(title)
                .font(CoffeeTheme.editorialTitle(20))
                .foregroundStyle(CoffeeTheme.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(CoffeeTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            if let actionTitle, let action {
                Button {
                    HapticsManager.shared.lightTap()
                    action()
                } label: {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(CoffeeTheme.roastAccent)
                        .clipShape(Capsule())
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 32)
    }
}

// MARK: - Simple Flow Layout for Tag & Flavor Chips
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth, currentX > 0 {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : currentX, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX, currentX > bounds.minX {
                currentX = bounds.minX
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
    }
}
