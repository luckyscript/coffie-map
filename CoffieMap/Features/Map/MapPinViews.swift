import SwiftUI

/// Xiaohongshu-inspired Polaroid Photo-Thumbnail Map Pin & state-differentiated cafe markers.
struct CafeMapPinView: View {
    let node: MapCafeNode
    let isSelected: Bool
    var showDetailName: Bool = false

    var body: some View {
        VStack(spacing: 2) {
            if node.hasPhotoPin, let uiImage = ThumbnailCache.shared.image(forKey: node.id.uuidString, data: node.thumbnailData) {
                photoPinBody(uiImage: uiImage)
            } else {
                symbolicPinBody
            }

            // Show cafe title pill when selected, saved (visited/wishlist), or zoomed closely into street level
            if isSelected || showDetailName || node.userStatus == .visited || node.userStatus == .wishlist {
                Text(shortDisplayName)
                    .font(.system(size: isSelected ? 11 : 10, weight: isSelected ? .bold : .semibold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(isSelected ? CoffeeTheme.roastAccent : CoffeeTheme.borderSubtle.opacity(0.6), lineWidth: isSelected ? 1.2 : 0.5)
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
            }
        }
        .scaleEffect(isSelected ? 1.18 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }

    private func photoPinBody(uiImage: UIImage) -> some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 46, height: 46)
                    .clipShape(.rect(cornerRadius: 11, style: .continuous))
                    .padding(3)
                    .background(Color.white)
                    .clipShape(.rect(cornerRadius: 13.5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13.5, style: .continuous)
                            .strokeBorder(
                                isSelected ? CoffeeTheme.roastAccent : Color.white.opacity(0.9),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )
                    .shadow(color: Color.black.opacity(isSelected ? 0.25 : 0.16), radius: isSelected ? 8 : 5, y: 3)

                // Subtle polaroid pointer tail
                PinPointerTriangle()
                    .fill(isSelected ? CoffeeTheme.roastAccent : Color.white)
                    .frame(width: 11, height: 6)
                    .offset(y: -1)
            }

            // Score pill bottom-right
            if let rating = node.averageRating {
                HStack(spacing: 2) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(CoffeeTheme.caramel)
                    Text(String(format: "%.1f", rating))
                        .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(CoffeeTheme.textPrimary)
                }
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(CoffeeTheme.surface)
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.14), radius: 2, y: 1)
                .offset(x: 6, y: -4)
            }

            // Gold favorite star badge top-right
            if node.isFavorite {
                Image(systemName: "star.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(CoffeeTheme.caramel, Color.white)
                    .offset(x: 5, y: -38)
            }
        }
        .opacity(node.businessStatus == .permanentlyClosed ? 0.45 : 1.0)
    }

    @ViewBuilder
    private var symbolicPinBody: some View {
        switch node.userStatus {
        case .visited:
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(CoffeeTheme.roastAccent)
                            .frame(width: 38, height: 38)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.white, lineWidth: 2)
                            )
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .shadow(color: CoffeeTheme.roastAccent.opacity(0.35), radius: 5, y: 2)

                    PinPointerTriangle()
                        .fill(CoffeeTheme.roastAccent)
                        .frame(width: 10, height: 5)
                        .offset(y: -1)
                }
                if node.isFavorite {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(CoffeeTheme.caramel, Color.white)
                        .offset(x: 5, y: -5)
                }
            }

        case .wishlist:
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(CoffeeTheme.caramel)
                        .frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }
                .shadow(color: CoffeeTheme.caramel.opacity(0.35), radius: 5, y: 2)
                PinPointerTriangle()
                    .fill(CoffeeTheme.caramel)
                    .frame(width: 9, height: 5)
                    .offset(y: -1)
            }

        case .none:
            ZStack {
                Circle()
                    .fill(CoffeeTheme.surface.opacity(0.96))
                    .frame(width: isSelected ? 32 : 28, height: isSelected ? 32 : 28)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                CoffeeTheme.roastAccent.opacity(isSelected ? 0.9 : 0.55),
                                lineWidth: isSelected ? 2 : 1.4
                            )
                    )
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: isSelected ? 13 : 11, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.roastAccent)
            }
            .shadow(color: Color.black.opacity(0.12), radius: 4, y: 2)
        }
    }

    private var shortDisplayName: String {
        let stripped = node.name.replacingOccurrences(of: "（[^）]*）", with: "", options: .regularExpression)
        if stripped.count <= 12 { return stripped }
        return String(stripped.prefix(11)) + "…"
    }

    private var accessibilityDescription: String {
        var parts = [node.name, node.userStatus.displayName]
        if let rating = node.averageRating {
            parts.append(String(format: "评分 %.1f 星", rating))
        }
        if !node.tagNames.isEmpty {
            parts.append(node.tagNames.prefix(3).joined(separator: "、"))
        }
        return parts.joined(separator: "，")
    }
}

/// Xiaohongshu-inspired Photo-Stack Cluster Bubble for zoomed-out city/district views.
struct ClusterPinAnnotationView: View {
    let payload: MapDisplayAnnotation.ClusterPayload

    var body: some View {
        VStack(spacing: 4) {
            if !payload.previewThumbnails.isEmpty {
                ZStack {
                    if payload.previewThumbnails.count >= 2,
                       let secondImg = UIImage(data: payload.previewThumbnails[1]) {
                        Image(uiImage: secondImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 42, height: 42)
                            .clipShape(.rect(cornerRadius: 10, style: .continuous))
                            .padding(2.5)
                            .background(Color.white)
                            .clipShape(.rect(cornerRadius: 12, style: .continuous))
                            .rotationEffect(.degrees(10))
                            .offset(x: 7, y: -3)
                            .shadow(color: Color.black.opacity(0.14), radius: 4, y: 2)
                    }
                    if let firstImg = UIImage(data: payload.previewThumbnails[0]) {
                        Image(uiImage: firstImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(.rect(cornerRadius: 10, style: .continuous))
                            .padding(2.5)
                            .background(Color.white)
                            .clipShape(.rect(cornerRadius: 12, style: .continuous))
                            .rotationEffect(.degrees(-5))
                            .shadow(color: Color.black.opacity(0.18), radius: 5, y: 3)
                    }
                }
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(payload.visitedCount > 0 ? CoffeeTheme.roastAccent : CoffeeTheme.caramel)
                    .frame(width: 7, height: 7)
                Text("\(payload.label) · \(payload.count)家")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(CoffeeTheme.surface.opacity(0.96))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 6, y: 3)
        }
    }
}

private struct PinPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
