import SwiftData
import SwiftUI

/// Creates a 2-6 stop Coffee Citywalk route with exact shortest-path optimization & MKDirections walking estimate.
struct CitywalkPlannerSheet: View {
    let availableSpots: [CafeSpot]
    var preselectedSpots: [CafeSpot] = []

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    @State private var routeTitle: String = "周末咖啡漫步路线"
    @State private var orderedStops: [CafeSpot] = []
    @State private var searchText = ""
    @State private var estimatedMeters: Double = 0
    @State private var estimatedSeconds: Double = 0
    @State private var isCalculating = false

    private var filteredCandidates: [CafeSpot] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let active = availableSpots.filter { $0.businessStatus == .active }
        if q.isEmpty { return active }
        return active.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.city.localizedCaseInsensitiveContains(q) || $0.district.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("路线名称") {
                    TextField("如：安福路—永康路半日手冲巡礼", text: $routeTitle)
                        .font(.system(size: 15, weight: .medium))
                }

                Section {
                    if orderedStops.isEmpty {
                        Text("从下方挑选 2~6 家咖啡馆串联成一条 Citywalk 步行路线")
                            .font(.system(size: 13))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    } else {
                        ForEach(Array(orderedStops.enumerated()), id: \.element.id) { idx, spot in
                            HStack(spacing: 10) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(CoffeeTheme.roastAccent)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(spot.name)
                                        .font(.system(size: 14, weight: .semibold))
                                    Text(spot.regionSummary)
                                        .font(.caption)
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                }
                                Spacer()
                                Button {
                                    orderedStops.remove(at: idx)
                                    Task { await recalculate() }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(CoffeeTheme.closedRed.opacity(0.8))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .onMove { from, to in
                            orderedStops.move(fromOffsets: from, toOffset: to)
                            Task { await recalculate() }
                        }

                        if orderedStops.count >= 2 {
                            HStack {
                                if isCalculating {
                                    ProgressView().controlSize(.small)
                                    Text("正在规划步行路径...")
                                        .font(.caption)
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                } else {
                                    Label(
                                        String(format: "总步行 %.1f km · 约 %d 分钟", estimatedMeters / 1000.0, max(1, Int(estimatedSeconds / 60))),
                                        systemImage: "figure.walk"
                                    )
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CoffeeTheme.openGreen)
                                }
                                Spacer()
                                if orderedStops.count >= 3 {
                                    Button("一键顺路重排") {
                                        optimizeStops()
                                    }
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                }
                            }
                        }

                        if orderedStops.count > 6 {
                            Text("贴心提示：单日咖啡因建议适度，推荐 2~5 站体验最佳。")
                                .font(.caption)
                                .foregroundStyle(CoffeeTheme.caramel)
                        }
                    }
                } header: {
                    HStack {
                        Text("已选站点（\(orderedStops.count)）")
                        Spacer()
                        if orderedStops.count >= 2 {
                            EditButton().font(.caption)
                        }
                    }
                }

                Section("挑选咖啡馆") {
                    ForEach(filteredCandidates) { spot in
                        let isSelected = orderedStops.contains(where: { $0.id == spot.id })
                        Button {
                            HapticsManager.shared.selection()
                            if let idx = orderedStops.firstIndex(where: { $0.id == spot.id }) {
                                orderedStops.remove(at: idx)
                            } else {
                                orderedStops.append(spot)
                            }
                            Task { await recalculate() }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(spot.name)
                                        .foregroundStyle(CoffeeTheme.textPrimary)
                                        .font(.system(size: 14, weight: .medium))
                                    Text("\(spot.regionSummary) · \(spot.userStatus.displayName)")
                                        .font(.caption)
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundStyle(isSelected ? CoffeeTheme.roastAccent : CoffeeTheme.textSecondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "搜索门店或城市")
            .navigationTitle("规划咖啡 Citywalk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("出发漫步") {
                        createAndStartRoute()
                    }
                    .fontWeight(.bold)
                    .disabled(orderedStops.count < 2)
                }
            }
            .onAppear {
                if !preselectedSpots.isEmpty && orderedStops.isEmpty {
                    orderedStops = Array(preselectedSpots.prefix(5))
                    Task { await recalculate() }
                }
            }
        }
    }

    private func optimizeStops() {
        HapticsManager.shared.success()
        let points = orderedStops.map { RoutePoint(id: $0.id, name: $0.name, latitude: $0.latitude, longitude: $0.longitude) }
        let optimal = RouteOptimizerService.optimizeOrder(points, fixStart: true)
        let map = Dictionary(uniqueKeysWithValues: orderedStops.map { ($0.id, $0) })
        orderedStops = optimal.compactMap { map[$0.id] }
        Task { await recalculate() }
    }

    private func recalculate() async {
        guard orderedStops.count >= 2 else {
            estimatedMeters = 0
            estimatedSeconds = 0
            return
        }
        isCalculating = true
        let points = orderedStops.map { RoutePoint(id: $0.id, name: $0.name, latitude: $0.latitude, longitude: $0.longitude) }
        let computed = await RouteOptimizerService.computeWalkingPath(for: points)
        estimatedMeters = computed.totalDistanceMeters
        estimatedSeconds = computed.totalWalkingSeconds
        isCalculating = false
    }

    private func createAndStartRoute() {
        let trimmed = routeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let route = CitywalkRoute(
            title: trimmed.isEmpty ? "我的咖啡漫步" : trimmed,
            status: .planning,
            estimatedDistanceMeters: estimatedMeters,
            estimatedWalkingSeconds: estimatedSeconds
        )
        context.insert(route)
        for (idx, spot) in orderedStops.enumerated() {
            let stop = CitywalkStop(route: route, spot: spot, orderIndex: idx, stopStatus: .pending)
            context.insert(stop)
        }
        try? context.save()
        dismiss()
        appState.startCitywalk(route, context: context)
    }
}
