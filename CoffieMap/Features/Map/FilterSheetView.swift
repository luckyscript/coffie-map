import SwiftUI

/// Multi-facet specialty coffee filter sheet implementing PRD AND/OR rules across 6 dimensions.
struct FilterSheetView: View {
    @Binding var criteria: MapFilterCriteria
    let allTags: [CafeTag]
    let matchedCount: Int

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Quick Status & Layer
                    VStack(alignment: .leading, spacing: 10) {
                        Text("状态与数据源")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(CoffeeTheme.textPrimary)

                        FlowLayout(spacing: 8) {
                            SpecialtyChipView(
                                title: "营业中",
                                sfSymbol: "clock.fill",
                                isSelected: criteria.openNowOnly,
                                accentColor: CoffeeTheme.openGreen
                            ) {
                                criteria.openNowOnly.toggle()
                            }
                            SpecialtyChipView(
                                title: "已打卡",
                                sfSymbol: "checkmark.seal.fill",
                                isSelected: criteria.visitedOnly
                            ) {
                                criteria.visitedOnly.toggle()
                                if criteria.visitedOnly { criteria.wishlistOnly = false }
                            }
                            SpecialtyChipView(
                                title: "想去",
                                sfSymbol: "bookmark.fill",
                                isSelected: criteria.wishlistOnly,
                                accentColor: CoffeeTheme.caramel
                            ) {
                                criteria.wishlistOnly.toggle()
                                if criteria.wishlistOnly { criteria.visitedOnly = false }
                            }
                            SpecialtyChipView(
                                title: "私藏宝藏",
                                sfSymbol: "star.fill",
                                isSelected: criteria.favoritesOnly,
                                accentColor: CoffeeTheme.caramel
                            ) {
                                criteria.favoritesOnly.toggle()
                            }
                        }
                    }

                    // 6 Specialty Tag Categories
                    ForEach(CafeTagCategory.allCases) { category in
                        let tagsInCategory = allTags
                            .filter { $0.category == category }
                            .sorted { $0.displayName < $1.displayName }

                        if !tagsInCategory.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(category.title)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(CoffeeTheme.textPrimary)
                                    Spacer()
                                    Text(category.usesAndWithinCategory ? "同时满足" : "满足任一")
                                        .font(.system(size: 11))
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                }

                                FlowLayout(spacing: 8) {
                                    ForEach(tagsInCategory) { tag in
                                        let selected = criteria.selectedTagKeys.contains(tag.key)
                                        SpecialtyChipView(
                                            title: tag.displayName,
                                            sfSymbol: tag.sfSymbol,
                                            isSelected: selected
                                        ) {
                                            if selected {
                                                criteria.selectedTagKeys.remove(tag.key)
                                            } else {
                                                criteria.selectedTagKeys.insert(tag.key)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle("咖啡专属筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("重置") {
                        HapticsManager.shared.lightTap()
                        criteria.reset()
                    }
                    .foregroundStyle(CoffeeTheme.textSecondary)
                    .disabled(criteria.activeFilterCount == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    HapticsManager.shared.mediumTap()
                    dismiss()
                } label: {
                    Text(matchedCount > 0 ? "查看 \(matchedCount) 家匹配咖啡馆" : "暂无匹配馆子（点击返回调整）")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(matchedCount > 0 ? CoffeeTheme.roastAccent : CoffeeTheme.textSecondary)
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
        }
    }
}
