import SwiftUI

/// Compact bottom-docked horizontal swipeable peek carousel with thumb-zone dismiss & swipe-down gesture.
struct MapCarouselView: View {
    let nodes: [MapCafeNode]
    @Binding var selectedNodeID: UUID?
    let locationManager: LocationManager
    let onTapDetail: (MapCafeNode) -> Void
    let onToggleWishlist: (MapCafeNode) -> Void
    let onCheckIn: (MapCafeNode) -> Void
    let onNavigate: (MapCafeNode) -> Void
    let onDismiss: () -> Void

    @State private var scrollID: UUID?
    @State private var dragOffsetY: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(Array(nodes.enumerated()), id: \.element.id) { index, node in
                    carouselCard(for: node, index: index)
                        .containerRelativeFrame(.horizontal) { width, _ in
                            max(280, width - 32)
                        }
                        .id(node.id)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 6)
        }
        // Critical: keeps ScrollView hugging the compact card height tightly at the bottom instead of floating center-screen
        .fixedSize(horizontal: false, vertical: true)
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $scrollID)
        .offset(y: max(0, dragOffsetY))
        .simultaneousGesture(
            DragGesture(minimumDistance: 14)
                .onChanged { value in
                    // Only respond to intentional vertical swipe-down (never steal horizontal card swiping)
                    if value.translation.height > 12 && value.translation.height > abs(value.translation.width) * 1.4 {
                        dragOffsetY = value.translation.height * 0.75
                    }
                }
                .onEnded { value in
                    if value.translation.height > 44 && value.translation.height > abs(value.translation.width) * 1.2 {
                        HapticsManager.shared.lightTap()
                        dragOffsetY = 0
                        onDismiss()
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            dragOffsetY = 0
                        }
                    }
                }
        )
        .onAppear {
            scrollID = selectedNodeID
        }
        .onChange(of: selectedNodeID) { _, newValue in
            if scrollID != newValue {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    scrollID = newValue
                }
            }
        }
        .onChange(of: scrollID) { _, newValue in
            if let newValue, selectedNodeID != newValue {
                HapticsManager.shared.lightTap()
                selectedNodeID = newValue
            }
        }
    }

    private func carouselCard(for node: MapCafeNode, index: Int) -> some View {
        VStack(spacing: 10) {
            // Subtle top swipe-down grabber + index hint
            HStack {
                Spacer()
                Capsule()
                    .fill(CoffeeTheme.borderSubtle)
                    .frame(width: 32, height: 3.5)
                Spacer()
            }
            .overlay(alignment: .trailing) {
                Text("\(index + 1)/\(nodes.count)")
                    .font(CoffeeTheme.receiptMono(10))
                    .foregroundStyle(CoffeeTheme.textSecondary.opacity(0.8))
            }

            HStack(spacing: 12) {
                coverThumbnail(for: node)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(node.name)
                            .font(CoffeeTheme.cardTitle(16))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let rating = node.averageRating {
                            ScoreBadgePill(score: rating, compact: true)
                        } else if node.userStatus == .wishlist {
                            Label("想去", systemImage: "bookmark.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(CoffeeTheme.caramel)
                        }
                    }

                    HStack(spacing: 6) {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(node.isOpenNow ? CoffeeTheme.openGreen : CoffeeTheme.closedRed)
                                .frame(width: 6, height: 6)
                            Text(node.isOpenNow ? "营业中" : "休息中")
                                .foregroundStyle(node.isOpenNow ? CoffeeTheme.openGreen : CoffeeTheme.closedRed)
                        }
                        if let dist = locationManager.formattedDistanceAndWalk(to: node.coordinate) {
                            Text("· \(dist)")
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        } else if !node.district.isEmpty {
                            Text("· \(node.city)\(node.district)")
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                        if node.estimatedAvgPrice > 0 {
                            Text("· \(CurrencyOption.symbol(for: node.currencyCode))\(Int(node.estimatedAvgPrice))")
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)

                    if !node.tagNames.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(node.tagNames.prefix(3), id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(CoffeeTheme.surfaceSecondary)
                                    .clipShape(Capsule())
                            }
                        }
                    } else {
                        Text(node.address.isEmpty ? "点此查看详情或补标咖啡属性" : node.address)
                            .font(.system(size: 11))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                HapticsManager.shared.selection()
                onTapDetail(node)
            }

            Divider()
                .overlay(CoffeeTheme.borderSubtle.opacity(0.6))

            // Thumb-zone bottom action bar: Close + Wishlist + Navigate + Check-in all within easy one-hand reach
            HStack(spacing: 8) {
                Button {
                    HapticsManager.shared.lightTap()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .frame(width: 34, height: 32)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Circle())
                }
                .accessibilityLabel("关闭卡片")

                Button {
                    HapticsManager.shared.lightTap()
                    onToggleWishlist(node)
                } label: {
                    Label(
                        node.userStatus == .wishlist ? "已想去" : "想去",
                        systemImage: node.userStatus == .wishlist ? "bookmark.fill" : "bookmark"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(node.userStatus == .wishlist ? CoffeeTheme.caramel : CoffeeTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(CoffeeTheme.surfaceSecondary)
                    .clipShape(Capsule())
                }

                Button {
                    HapticsManager.shared.lightTap()
                    onNavigate(node)
                } label: {
                    Label("导航", systemImage: "location.north.line.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Capsule())
                }

                Button {
                    HapticsManager.shared.mediumTap()
                    onCheckIn(node)
                } label: {
                    Label("打卡", systemImage: "cup.and.saucer.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(CoffeeTheme.roastAccent)
                        .clipShape(Capsule())
                }
            }
            .buttonStyle(.plain)
        }
        .coffeeCard(padding: 12, cornerRadius: 20)
    }

    @ViewBuilder
    private func coverThumbnail(for node: MapCafeNode) -> some View {
        if let img = ThumbnailCache.shared.image(forKey: node.id.uuidString, data: node.thumbnailData) {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: 66, height: 66)
                .clipShape(.rect(cornerRadius: 13, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [CoffeeTheme.surfaceSecondary, CoffeeTheme.borderSubtle.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 4) {
                    Image(systemName: node.userStatus == .wishlist ? "bookmark.fill" : "cup.and.saucer.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(node.userStatus == .wishlist ? CoffeeTheme.caramel : CoffeeTheme.roastAccent)
                    Text(node.city.isEmpty ? "发现" : node.city)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
            }
            .frame(width: 66, height: 66)
        }
    }
}
