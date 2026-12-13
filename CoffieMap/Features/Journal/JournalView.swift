import SwiftData
import SwiftUI

enum JournalDisplayStyle: String, CaseIterable {
    case photoWall   // 小红书瀑布流回忆照片墙
    case timeline    // FocusPomo 极简秩序时间轴
}

/// Tab 2: Dual-view Coffee Journal (Xiaohongshu Masonry Photo Wall <-> FocusPomo Minimal Timeline) + Monthly Coffee Bill.
struct JournalView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \CheckInRecord.visitedAt, order: .reverse) private var checkIns: [CheckInRecord]

    @State private var displayStyle: JournalDisplayStyle = .photoWall
    @State private var searchText = ""
    @State private var filterHighRatedOnly = false
    @State private var selectedFlavorFamily: FlavorFamily?
    @State private var displayedMonthDate: Date = Date()
    @State private var selectedRecord: CheckInRecord?

    private var monthlyRecords: [CheckInRecord] {
        let cal = Calendar.current
        return checkIns.filter {
            cal.isDate($0.visitedAt, equalTo: displayedMonthDate, toGranularity: .month)
        }
    }

    private var filteredRecords: [CheckInRecord] {
        checkIns.filter { record in
            if filterHighRatedOnly && record.overallRating < 4.5 { return false }
            if let family = selectedFlavorFamily {
                if !record.allFlavorNotes.contains(where: { $0.family == family }) {
                    return false
                }
            }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !q.isEmpty {
                let drinksText = record.sortedDrinks.map { "\($0.name) \($0.beanOrigin)" }.joined(separator: " ")
                let flavorsText = record.allFlavorNotes.map(\.displayName).joined(separator: " ")
                let haystack = "\(record.spot?.name ?? "") \(record.spot?.city ?? "") \(record.notes) \(drinksText) \(flavorsText)"
                if !haystack.localizedCaseInsensitiveContains(q) {
                    return false
                }
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    monthlyBillCard
                    filterRail

                    if filteredRecords.isEmpty {
                        CoffeeEmptyStateView(
                            sfSymbol: "cup.and.saucer",
                            title: checkIns.isEmpty ? "第一杯香气，从这里落笔" : "没有找到匹配的手账记录",
                            message: checkIns.isEmpty
                                ? "记录喝过的第一家好店，照片墙与玻璃豆罐将从此刻开始装满。"
                                : "试试清空搜索关键词或放宽风味筛选。",
                            actionTitle: checkIns.isEmpty ? "去记录第一杯" : "重置筛选"
                        ) {
                            if checkIns.isEmpty {
                                appState.checkInContext = CheckInLaunchContext()
                            } else {
                                searchText = ""
                                filterHighRatedOnly = false
                                selectedFlavorFamily = nil
                            }
                        }
                    } else {
                        switch displayStyle {
                        case .photoWall:
                            masonryPhotoWall
                        case .timeline:
                            minimalTimelineList
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 86)
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle("咖啡手账")
            .searchable(text: $searchText, prompt: "搜店名、豆子产区、风味或随记")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 8) {
                        Picker("视图模式", selection: $displayStyle) {
                            Image(systemName: "square.grid.2x2.fill").tag(JournalDisplayStyle.photoWall)
                            Image(systemName: "list.bullet.indent").tag(JournalDisplayStyle.timeline)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 88)
                        .onChange(of: displayStyle) { _, _ in
                            HapticsManager.shared.selection()
                        }

                        Button {
                            HapticsManager.shared.mediumTap()
                            appState.checkInContext = CheckInLaunchContext()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(CoffeeTheme.roastAccent)
                        }
                    }
                }
            }
            .sheet(item: $selectedRecord) { record in
                CheckInDetailView(record: record)
            }
        }
    }

    // MARK: - Monthly Bill Card (FocusPomo Clean Metric Aesthetic)

    private var monthlyBillCard: some View {
        let cupCount = max(monthlyRecords.count, monthlyRecords.flatMap(\.sortedDrinks).count)
        let uniqueShops = Set(monthlyRecords.compactMap { $0.spot?.id }).count
        let cnyTotal = monthlyRecords.filter { $0.currencyCode == "CNY" }.reduce(0.0) { $0 + $1.computedCost }
        let avgCny = monthlyRecords.filter { $0.currencyCode == "CNY" && $0.computedCost > 0 }
        let avgCost = avgCny.isEmpty ? 0 : cnyTotal / Double(avgCny.count)

        let topBrew: String = {
            var counts: [BrewMethod: Int] = [:]
            for d in monthlyRecords.flatMap(\.sortedDrinks) { counts[d.brewMethod, default: 0] += 1 }
            return counts.max(by: { $0.value < $1.value })?.key.displayName ?? "待探索"
        }()

        return VStack(spacing: 14) {
            HStack {
                Button {
                    HapticsManager.shared.selection()
                    displayedMonthDate = Calendar.current.date(byAdding: .month, value: -1, to: displayedMonthDate) ?? displayedMonthDate
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Circle())
                }

                Spacer()
                Text(monthTitle(displayedMonthDate))
                    .font(CoffeeTheme.editorialTitle(18))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()

                Button {
                    HapticsManager.shared.selection()
                    displayedMonthDate = Calendar.current.date(byAdding: .month, value: 1, to: displayedMonthDate) ?? displayedMonthDate
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Circle())
                }
            }

            HStack(spacing: 0) {
                metricColumn(value: "\(cupCount)", label: "本月杯数")
                Divider().frame(height: 28)
                metricColumn(value: "\(uniqueShops)", label: "探访馆子")
                Divider().frame(height: 28)
                metricColumn(value: "¥\(Int(cnyTotal))", label: "人民币账单")
            }

            HStack {
                Text(avgCost > 0 ? String(format: "均价 ¥%.1f/杯 · 最爱 %@", avgCost, topBrew) : "最爱品类：\(topBrew)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                Spacer()
                Button {
                    HapticsManager.shared.lightTap()
                    appState.selectedTab = .passport
                } label: {
                    Label("查看玻璃豆罐", systemImage: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                }
            }
        }
        .coffeeCard(padding: 15, cornerRadius: 20)
    }

    private func metricColumn(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(CoffeeTheme.metricNumber(22))
                .foregroundStyle(CoffeeTheme.textPrimary)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(CoffeeTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Filter Rail

    private var filterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                SpecialtyChipView(
                    title: "4.5★ 以上",
                    sfSymbol: "star.fill",
                    isSelected: filterHighRatedOnly,
                    accentColor: CoffeeTheme.caramel
                ) {
                    filterHighRatedOnly.toggle()
                }

                ForEach(FlavorFamily.allCases) { family in
                    let selected = selectedFlavorFamily == family
                    SpecialtyChipView(
                        title: family.title,
                        isSelected: selected,
                        accentColor: family.color
                    ) {
                        selectedFlavorFamily = selected ? nil : family
                    }
                }
            }
        }
    }

    // MARK: - View 1: Xiaohongshu 2-Column Masonry Photo Wall

    private var masonryPhotoWall: some View {
        let leftColumn = filteredRecords.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        let rightColumn = filteredRecords.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)

        return HStack(alignment: .top, spacing: 11) {
            LazyVStack(spacing: 12) {
                ForEach(Array(leftColumn.enumerated()), id: \.element.id) { idx, record in
                    masonryCard(record: record, tallAspect: idx % 2 == 0)
                }
            }
            LazyVStack(spacing: 12) {
                ForEach(Array(rightColumn.enumerated()), id: \.element.id) { idx, record in
                    masonryCard(record: record, tallAspect: idx % 2 == 1)
                }
            }
        }
    }

    private func masonryCard(record: CheckInRecord, tallAspect: Bool) -> some View {
        Button {
            HapticsManager.shared.selection()
            selectedRecord = record
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    if let thumb = record.coverPhoto?.thumbnailData ?? record.coverPhoto?.imageData,
                       let img = UIImage(data: thumb) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(minWidth: 0, maxWidth: .infinity)
                            .frame(height: tallAspect ? 205 : 158)
                            .clipped()
                    } else {
                        ZStack {
                            LinearGradient(
                                colors: [CoffeeTheme.surfaceSecondary, CoffeeTheme.roastAccent.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            VStack(spacing: 6) {
                                Image(systemName: record.primaryDrink?.brewMethod.sfSymbol ?? "cup.and.saucer.fill")
                                    .font(.system(size: 26))
                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                Text(record.primaryDrink?.name ?? "咖啡记忆")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                    .padding(.horizontal, 10)
                                    .lineLimit(1)
                            }
                        }
                        .frame(height: 142)
                    }

                    ScoreBadgePill(score: record.overallRating, compact: true)
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(record.spot?.name ?? "独立咖啡馆")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                        .lineLimit(1)

                    Text(record.primaryDrink?.name ?? "探店打卡")
                        .font(.system(size: 11))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .lineLimit(1)

                    if let firstFlavor = record.allFlavorNotes.first {
                        HStack(spacing: 4) {
                            FlavorChipView(flavor: firstFlavor, compact: true)
                            Spacer(minLength: 2)
                            Text(shortDayString(record.visitedAt))
                                .font(.system(size: 10))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                    } else {
                        Text(shortDayString(record.visitedAt))
                            .font(.system(size: 10))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                }
                .padding(10)
            }
            .background(CoffeeTheme.surface)
            .clipShape(.rect(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(CoffeeTheme.borderSubtle.opacity(0.75), lineWidth: 0.7)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }

    // MARK: - View 2: FocusPomo Minimalist Chronological Timeline

    private var minimalTimelineList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(filteredRecords.enumerated()), id: \.element.id) { idx, record in
                HStack(alignment: .top, spacing: 12) {
                    // Left minimal hairline + roast-colored node
                    VStack(spacing: 0) {
                        Circle()
                            .fill(CoffeeTheme.roastColor(for: record.primaryDrink?.roastLevel ?? 3))
                            .frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(CoffeeTheme.canvas, lineWidth: 2))
                            .padding(.top, 16)
                        if idx < filteredRecords.count - 1 {
                            Rectangle()
                                .fill(CoffeeTheme.borderSubtle)
                                .frame(width: 1.5)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 14)

                    // Right spacious FocusPomo card
                    Button {
                        HapticsManager.shared.selection()
                        selectedRecord = record
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(record.visitedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(CoffeeTheme.receiptMono(11))
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                    Text(record.spot?.name ?? "咖啡馆")
                                        .font(CoffeeTheme.cardTitle(16))
                                        .foregroundStyle(CoffeeTheme.textPrimary)
                                }
                                Spacer()
                                ScoreBadgePill(score: record.overallRating, compact: true)
                            }

                            HStack(spacing: 10) {
                                if let thumb = record.coverPhoto?.thumbnailData ?? record.coverPhoto?.imageData,
                                   let img = UIImage(data: thumb) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 64, height: 64)
                                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(record.primaryDrink?.name ?? "咖啡")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                        Spacer()
                                        if record.computedCost > 0 {
                                            Text("\(CurrencyOption.symbol(for: record.currencyCode))\(Int(record.computedCost))")
                                                .font(CoffeeTheme.receiptMono(12))
                                                .foregroundStyle(CoffeeTheme.roastAccent)
                                        }
                                    }

                                    if !record.notes.isEmpty {
                                        Text(record.notes)
                                            .font(.system(size: 12))
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                            .lineLimit(2)
                                    }

                                    if !record.allFlavorNotes.isEmpty {
                                        HStack(spacing: 4) {
                                            ForEach(record.allFlavorNotes.prefix(3)) { note in
                                                FlavorChipView(flavor: note, compact: true)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .coffeeCard(padding: 14, cornerRadius: 16)
                        .padding(.bottom, 12)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy 年 M 月"
        return formatter.string(from: date)
    }

    private func shortDayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d"
        return formatter.string(from: date)
    }
}
