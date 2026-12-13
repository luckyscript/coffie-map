import SwiftData
import SwiftUI

private enum PassportSegment: String, CaseIterable, Identifiable {
    case lists
    case citywalk
    case atlas

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lists: "我的清单"
        case .citywalk: "Citywalk"
        case .atlas: "版图与 DNA"
        }
    }
}

/// Tab 3: Physics Glass Coffee Bean Jar + Passport Stats + Lists + Citywalk + Coffee Atlas & Badges.
struct PassportView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState

    @Query(sort: \CafeSpot.updatedAt, order: .reverse) private var spots: [CafeSpot]
    @Query(sort: \CheckInRecord.visitedAt, order: .reverse) private var checkIns: [CheckInRecord]
    @Query(sort: \CafeList.sortOrder) private var customLists: [CafeList]
    @Query(sort: \CitywalkRoute.createdAt, order: .reverse) private var routes: [CitywalkRoute]

    @State private var selectedSegment: PassportSegment = .lists
    @State private var jarMonthDate: Date = Date()
    @State private var selectedBeanRecord: CheckInRecord?
    @State private var plannerPreselectedSpots: [CafeSpot]?

    private var monthCheckIns: [CheckInRecord] {
        let cal = Calendar.current
        return checkIns.filter { cal.isDate($0.visitedAt, equalTo: jarMonthDate, toGranularity: .month) }
    }

    private var litCityCount: Int {
        Set(spots.filter { $0.userStatus == .visited || $0.visitCount > 0 }.map(\.city).filter { !$0.isEmpty }).count
    }

    private var visitedCafeCount: Int {
        spots.filter { $0.userStatus == .visited || $0.visitCount > 0 }.count
    }

    private var totalCupCount: Int {
        max(checkIns.count, checkIns.flatMap(\.sortedDrinks).count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Hero Centerpiece: FocusPomo-Inspired Physics Coffee Bean Jar + Passport Summary
                    VStack(spacing: 16) {
                        BeanJarView(
                            monthDate: jarMonthDate,
                            monthCheckIns: monthCheckIns,
                            dropTrigger: appState.beanJarDropCounter,
                            onPreviousMonth: {
                                jarMonthDate = Calendar.current.date(byAdding: .month, value: -1, to: jarMonthDate) ?? jarMonthDate
                            },
                            onNextMonth: {
                                jarMonthDate = Calendar.current.date(byAdding: .month, value: 1, to: jarMonthDate) ?? jarMonthDate
                            },
                            onOpenCheckIn: { record in
                                selectedBeanRecord = record
                            },
                            onShareJar: {
                                let cal = Calendar.current
                                appState.shareTarget = .monthlyJar(
                                    year: cal.component(.year, from: jarMonthDate),
                                    month: cal.component(.month, from: jarMonthDate),
                                    checkIns: monthCheckIns
                                )
                            }
                        )

                        Divider().overlay(CoffeeTheme.borderSubtle.opacity(0.7))

                        // Passport key metrics strip
                        HStack(spacing: 0) {
                            passportMetric(value: "\(litCityCount)", label: "已点亮城市")
                            Divider().frame(height: 26)
                            passportMetric(value: "\(visitedCafeCount)", label: "探访咖啡馆")
                            Divider().frame(height: 26)
                            passportMetric(value: "\(totalCupCount)", label: "累计品尝杯数")
                        }
                    }
                    .coffeeCard(padding: 16, cornerRadius: 24)

                    // Native Segmented Picker
                    Picker("分区", selection: $selectedSegment) {
                        ForEach(PassportSegment.allCases) { seg in
                            Text(seg.title).tag(seg)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: selectedSegment) { _, _ in
                        HapticsManager.shared.selection()
                    }

                    // Active Segment Content
                    switch selectedSegment {
                    case .lists:
                        ListsCollectionSection(
                            spots: spots,
                            lists: customLists,
                            onOpenSpotOnMap: { targetSpots in
                                appState.focusMap(on: targetSpots)
                            },
                            onPlanCitywalkFromSpots: { targetSpots in
                                plannerPreselectedSpots = targetSpots
                            }
                        )

                    case .citywalk:
                        citywalkSection

                    case .atlas:
                        CoffeeAtlasAndInsightsSection(
                            spots: spots,
                            checkIns: checkIns,
                            routes: routes,
                            onFocusCityOnMap: { citySpots in
                                appState.focusMap(on: citySpots)
                            }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 86)
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle("咖啡护照")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        HapticsManager.shared.lightTap()
                        appState.isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundStyle(CoffeeTheme.textPrimary)
                    }
                }
            }
            .sheet(item: $selectedBeanRecord) { record in
                CheckInDetailView(record: record)
            }
            .sheet(
                isPresented: Binding(
                    get: { plannerPreselectedSpots != nil },
                    set: { if !$0 { plannerPreselectedSpots = nil } }
                )
            ) {
                CitywalkPlannerSheet(
                    availableSpots: spots,
                    preselectedSpots: plannerPreselectedSpots ?? []
                )
            }
        }
    }

    private func passportMetric(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(CoffeeTheme.metricNumber(20))
                .foregroundStyle(CoffeeTheme.textPrimary)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(CoffeeTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Citywalk Routes List

    private var citywalkSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("我的咖啡漫步路线")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                Spacer()
                Button {
                    HapticsManager.shared.lightTap()
                    plannerPreselectedSpots = []
                } label: {
                    Label("新建路线", systemImage: "plus.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                }
            }

            if routes.isEmpty {
                CoffeeEmptyStateView(
                    sfSymbol: "figure.walk",
                    title: "用脚步丈量一座城市的咖啡香",
                    message: "挑选 2~6 家心仪的馆子，自动规划最优步行路线并逐站打卡。",
                    actionTitle: "规划第一条 Citywalk"
                ) {
                    plannerPreselectedSpots = []
                }
            } else {
                ForEach(routes) { route in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(route.title)
                                .font(CoffeeTheme.cardTitle(16))
                                .foregroundStyle(CoffeeTheme.textPrimary)
                            Spacer()
                            routeStatusPill(route.status)
                        }

                        Text(route.sortedStops.compactMap { $0.spot?.name }.joined(separator: " → "))
                            .font(.system(size: 12))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .lineLimit(2)

                        HStack(spacing: 12) {
                            Label("\(route.sortedStops.count) 站", systemImage: "mappin.and.ellipse")
                            Label(String(format: "%.1f km", max(0.2, route.estimatedDistanceMeters / 1000.0)), systemImage: "figure.walk")
                            Label("\(max(5, Int(route.estimatedWalkingSeconds / 60))) 分钟", systemImage: "clock")
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CoffeeTheme.textSecondary)

                        HStack(spacing: 10) {
                            Button {
                                HapticsManager.shared.mediumTap()
                                // Reset stops if re-walking a completed route
                                if route.status == .completed {
                                    for stop in route.sortedStops { stop.stopStatus = .pending }
                                }
                                appState.startCitywalk(route, context: context)
                            } label: {
                                Label(route.status == .active ? "继续漫步" : "出发漫步", systemImage: "play.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(CoffeeTheme.roastAccent)
                                    .clipShape(Capsule())
                            }

                            Button {
                                HapticsManager.shared.lightTap()
                                appState.shareTarget = .citywalk(route)
                            } label: {
                                Label("路线海报", systemImage: "square.and.arrow.up")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CoffeeTheme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(CoffeeTheme.surfaceSecondary)
                                    .clipShape(Capsule())
                            }

                            Spacer()

                            Button(role: .destructive) {
                                context.delete(route)
                                try? context.save()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .coffeeCard(padding: 14, cornerRadius: 18)
                }
            }
        }
    }

    private func routeStatusPill(_ status: CitywalkStatus) -> some View {
        let (text, color): (String, Color) = switch status {
        case .planning: ("待出发", CoffeeTheme.caramel)
        case .active: ("漫步中", CoffeeTheme.openGreen)
        case .completed: ("已完走", CoffeeTheme.roastAccent)
        }
        return Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }
}
