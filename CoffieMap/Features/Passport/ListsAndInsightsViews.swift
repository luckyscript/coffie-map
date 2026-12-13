import SwiftData
import SwiftUI

enum SmartListKind: String, Identifiable {
    case wishlist
    case visited
    case favorites

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wishlist: "想去清单"
        case .visited: "已打卡"
        case .favorites: "私藏宝藏"
        }
    }

    var sfSymbol: String {
        switch self {
        case .wishlist: "bookmark.fill"
        case .visited: "cup.and.saucer.fill"
        case .favorites: "star.fill"
        }
    }

    var color: Color {
        switch self {
        case .wishlist: CoffeeTheme.caramel
        case .visited: CoffeeTheme.roastAccent
        case .favorites: Color(hex: 0xC48F35)
        }
    }
}

/// Smart Lists (Wishlist / Visited / Favorites) + Custom Lists with Map Focus & `.coffielist.json` Export.
struct ListsCollectionSection: View {
    let spots: [CafeSpot]
    let lists: [CafeList]
    let onOpenSpotOnMap: ([CafeSpot]) -> Void
    let onPlanCitywalkFromSpots: ([CafeSpot]) -> Void

    @Environment(\.modelContext) private var context

    @State private var selectedSmartList: SmartListKind?
    @State private var selectedCustomList: CafeList?
    @State private var isCreatingNewList = false
    @State private var newListTitle = ""
    @State private var newListSubtitle = ""

    private var wishlistSpots: [CafeSpot] { spots.filter { $0.userStatus == .wishlist } }
    private var visitedSpots: [CafeSpot] { spots.filter { $0.userStatus == .visited || $0.visitCount > 0 } }
    private var favoriteSpots: [CafeSpot] { spots.filter(\.isFavorite) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // 3 Smart Lists
            VStack(alignment: .leading, spacing: 10) {
                Text("智能清单")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textSecondary)

                HStack(spacing: 10) {
                    smartListCard(kind: .wishlist, count: wishlistSpots.count)
                    smartListCard(kind: .visited, count: visitedSpots.count)
                    smartListCard(kind: .favorites, count: favoriteSpots.count)
                }
            }

            // Custom Themed Lists
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("我的主题清单")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    Spacer()
                    Button {
                        HapticsManager.shared.lightTap()
                        isCreatingNewList = true
                    } label: {
                        Label("新建清单", systemImage: "plus")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }
                }

                if lists.isEmpty {
                    CoffeeEmptyStateView(
                        sfSymbol: "folder.badge.plus",
                        title: "整理你的私藏咖啡专辑",
                        message: "创建「雨天看书馆子」「东京手冲巡礼」等主题清单，还可一键导出发给同好。",
                        actionTitle: "新建第一个清单"
                    ) {
                        isCreatingNewList = true
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(lists) { list in
                            Button {
                                HapticsManager.shared.selection()
                                selectedCustomList = list
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color(hexString: list.accentHex).opacity(0.14))
                                            .frame(width: 44, height: 44)
                                        Image(systemName: list.iconName)
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(Color(hexString: list.accentHex))
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(list.title)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(list.subtitle.isEmpty ? "\(list.sortedItems.count) 家门店" : "\(list.subtitle) · \(list.sortedItems.count) 家")
                                            .font(.system(size: 12))
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                }
                                .coffeeCard(padding: 12, cornerRadius: 16)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .sheet(item: $selectedSmartList) { kind in
            let listSpots: [CafeSpot] = switch kind {
            case .wishlist: wishlistSpots
            case .visited: visitedSpots
            case .favorites: favoriteSpots
            }
            SmartListDetailSheet(
                title: kind.title,
                spots: listSpots,
                onViewOnMap: {
                    selectedSmartList = nil
                    onOpenSpotOnMap(listSpots)
                },
                onPlanCitywalk: {
                    selectedSmartList = nil
                    onPlanCitywalkFromSpots(listSpots)
                }
            )
        }
        .sheet(item: $selectedCustomList) { list in
            CustomListDetailSheet(
                list: list,
                onViewOnMap: {
                    selectedCustomList = nil
                    onOpenSpotOnMap(list.spots)
                },
                onPlanCitywalk: {
                    selectedCustomList = nil
                    onPlanCitywalkFromSpots(list.spots)
                }
            )
        }
        .alert("新建主题清单", isPresented: $isCreatingNewList) {
            TextField("清单标题（如：周末手冲宝藏）", text: $newListTitle)
            TextField("一句话简介（选填）", text: $newListSubtitle)
            Button("取消", role: .cancel) {
                newListTitle = ""
                newListSubtitle = ""
            }
            Button("创建") {
                let trimmed = newListTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                let created = CafeList(
                    title: trimmed,
                    subtitle: newListSubtitle.trimmingCharacters(in: .whitespacesAndNewlines),
                    iconName: "sparkles",
                    accentHex: "5C3A21",
                    sortOrder: lists.count
                )
                context.insert(created)
                try? context.save()
                newListTitle = ""
                newListSubtitle = ""
                HapticsManager.shared.success()
            }
        }
    }

    private func smartListCard(kind: SmartListKind, count: Int) -> some View {
        Button {
            HapticsManager.shared.lightTap()
            selectedSmartList = kind
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: kind.sfSymbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(kind.color)
                    Spacer()
                    Text("\(count)")
                        .font(CoffeeTheme.metricNumber(20))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                }
                Text(kind.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .coffeeCard(padding: 12, cornerRadius: 16)
        }
        .buttonStyle(.plain)
    }
}

private struct SmartListDetailSheet: View {
    let title: String
    let spots: [CafeSpot]
    let onViewOnMap: () -> Void
    let onPlanCitywalk: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if spots.isEmpty {
                    CoffeeEmptyStateView(
                        sfSymbol: "bookmark",
                        title: "清单还是空的",
                        message: "在地图上逛逛精品馆子，随手点亮想去或记录第一杯吧。"
                    )
                } else {
                    List {
                        Section {
                            Button(action: onViewOnMap) {
                                Label("在地图上查看全部 \(spots.count) 家门店", systemImage: "map.fill")
                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                    .fontWeight(.semibold)
                            }
                            if spots.count >= 2 {
                                Button(action: onPlanCitywalk) {
                                    Label("一键规划咖啡 Citywalk 路线", systemImage: "figure.walk")
                                        .foregroundStyle(CoffeeTheme.openGreen)
                                        .fontWeight(.semibold)
                                }
                            }
                        }

                        Section("门店列表") {
                            ForEach(spots) { spot in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(spot.name)
                                            .font(.system(size: 15, weight: .semibold))
                                        Text(spot.regionSummary)
                                            .font(.caption)
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                    }
                                    Spacer()
                                    if let rating = spot.averageRating {
                                        ScoreBadgePill(score: rating, compact: true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

private struct CustomListDetailSheet: View {
    let list: CafeList
    let onViewOnMap: () -> Void
    let onPlanCitywalk: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var exportedURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if !list.subtitle.isEmpty {
                        Text(list.subtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }

                    if !list.spots.isEmpty {
                        Button(action: onViewOnMap) {
                            Label("在地图上查看此清单（\(list.spots.count) 家）", systemImage: "map.fill")
                                .foregroundStyle(CoffeeTheme.roastAccent)
                                .fontWeight(.semibold)
                        }
                    }

                    if list.spots.count >= 2 {
                        Button(action: onPlanCitywalk) {
                            Label("从本清单规划 Citywalk 路线", systemImage: "figure.walk")
                                .foregroundStyle(CoffeeTheme.openGreen)
                                .fontWeight(.semibold)
                        }
                    }

                    if let url = exportedURL {
                        ShareLink(item: url) {
                            Label("分享清单包给好友 (.coffielist.json)", systemImage: "square.and.arrow.up")
                                .foregroundStyle(CoffeeTheme.caramel)
                                .fontWeight(.semibold)
                        }
                    }
                }

                Section("清单门店") {
                    if list.sortedItems.isEmpty {
                        Text("还没有添加门店，在任意咖啡馆详情页点击「清单」即可收录。")
                            .font(.system(size: 13))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    } else {
                        ForEach(list.sortedItems) { item in
                            if let spot = item.spot {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(spot.name)
                                        .font(.system(size: 15, weight: .semibold))
                                    Text(item.recommendReason.isEmpty ? spot.regionSummary : item.recommendReason)
                                        .font(.caption)
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                        .lineLimit(2)
                                }
                            }
                        }
                        .onDelete { offsets in
                            let current = list.sortedItems
                            for idx in offsets {
                                context.delete(current[idx])
                            }
                            try? context.save()
                        }
                    }
                }
            }
            .navigationTitle(list.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                exportedURL = try? BackupExportService.exportListJSON(list)
            }
        }
    }
}
