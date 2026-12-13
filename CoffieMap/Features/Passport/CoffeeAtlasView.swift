import Charts
import MapKit
import SwiftUI

struct CityFootprintSummary: Identifiable {
    let city: String
    let countryCode: String
    let shopCount: Int
    let visitCount: Int
    let latitude: Double
    let longitude: Double
    let coverThumb: Data?
    let spots: [CafeSpot]

    var id: String { "\(countryCode)-\(city)" }
}

/// Interactive Coffee Atlas Map + Swift Charts Insights + Flavor DNA + 12 Passport Milestone Badges.
struct CoffeeAtlasAndInsightsSection: View {
    let spots: [CafeSpot]
    let checkIns: [CheckInRecord]
    let routes: [CitywalkRoute]
    let onFocusCityOnMap: ([CafeSpot]) -> Void

    @State private var selectedCitySummary: CityFootprintSummary?

    private var citySummaries: [CityFootprintSummary] {
        let visited = spots.filter { $0.userStatus == .visited || $0.visitCount > 0 }
        let grouped = Dictionary(grouping: visited) { $0.city.isEmpty ? "探索中" : $0.city }

        return grouped.map { city, citySpots in
            let avgLat = citySpots.reduce(0.0) { $0 + $1.latitude } / Double(citySpots.count)
            let avgLon = citySpots.reduce(0.0) { $0 + $1.longitude } / Double(citySpots.count)
            let totalVisits = citySpots.reduce(0) { $0 + max(1, $1.visitCount) }
            let thumb = citySpots.compactMap(\.latestCoverThumbnailData).first
            return CityFootprintSummary(
                city: city,
                countryCode: citySpots.first?.countryCode ?? "CN",
                shopCount: citySpots.count,
                visitCount: totalVisits,
                latitude: avgLat,
                longitude: avgLon,
                coverThumb: thumb,
                spots: citySpots
            )
        }
        .sorted { $0.visitCount > $1.visitCount }
    }

    private var flavorDNA: FlavorDNAProfile {
        BadgeEngine.buildFlavorDNA(from: checkIns)
    }

    private var badges: [EvaluatedBadge] {
        BadgeEngine.evaluate(spots: spots, checkIns: checkIns, routes: routes)
    }

    private var brewChartData: [(name: String, count: Int)] {
        var counts: [BrewMethod: Int] = [:]
        for d in checkIns.flatMap(\.sortedDrinks) {
            counts[d.brewMethod, default: 0] += 1
        }
        return counts
            .map { (name: $0.key.displayName, count: $0.value) }
            .sorted { $0.count > $1.count }
            .prefix(5)
            .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            atlasMapCard
            flavorDNACard
            if !brewChartData.isEmpty {
                brewDistributionChartCard
            }
            badgesGridCard
        }
        .sheet(item: $selectedCitySummary) { summary in
            cityDetailSheet(summary)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Interactive City Light-Up Atlas Map

    private var atlasMapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("点亮咖啡版图（Coffee Atlas）")
                    .font(CoffeeTheme.cardTitle(16))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Text("\(citySummaries.count) 座城市已点亮")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.caramel)
            }

            Map {
                ForEach(citySummaries) { city in
                    Annotation("", coordinate: CLLocationCoordinate2D(latitude: city.latitude, longitude: city.longitude)) {
                        Button {
                            HapticsManager.shared.selection()
                            selectedCitySummary = city
                        } label: {
                            HStack(spacing: 5) {
                                if let thumb = city.coverThumb, let img = UIImage(data: thumb) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 22, height: 22)
                                        .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill(CoffeeTheme.roastColor(for: min(5, city.shopCount + 1)))
                                        .frame(width: 10, height: 10)
                                }
                                Text("\(city.city) · \(city.shopCount)")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(CoffeeTheme.textPrimary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(CoffeeTheme.surface.opacity(0.95))
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(CoffeeTheme.caramel, lineWidth: 1.2))
                            .shadow(color: Color.black.opacity(0.14), radius: 5, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .frame(height: 195)
            .clipShape(.rect(cornerRadius: 16, style: .continuous))

            if !citySummaries.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(citySummaries) { city in
                            Button {
                                HapticsManager.shared.lightTap()
                                selectedCitySummary = city
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(CoffeeTheme.roastColor(for: min(5, city.shopCount + 1)))
                                        .frame(width: 8, height: 8)
                                    Text(city.city)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CoffeeTheme.textPrimary)
                                    Text("\(city.shopCount)馆")
                                        .font(.system(size: 11))
                                        .foregroundStyle(CoffeeTheme.textSecondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(CoffeeTheme.surfaceSecondary)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .coffeeCard(padding: 15, cornerRadius: 20)
    }

    // MARK: - Flavor DNA Card

    private var flavorDNACard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("个人风味 DNA", systemImage: "sparkles")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(CoffeeTheme.caramel)
                Spacer()
                if let avgRoast = flavorDNA.averageRoast {
                    Text(String(format: "平均烘焙度 %.1f / 5", avgRoast))
                        .font(CoffeeTheme.receiptMono(11))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
            }

            Text(flavorDNA.headline)
                .font(CoffeeTheme.editorialTitle(20))
                .foregroundStyle(CoffeeTheme.textPrimary)

            Text(flavorDNA.summary)
                .font(.system(size: 13))
                .foregroundStyle(CoffeeTheme.textSecondary)
                .lineSpacing(3)

            if !flavorDNA.topFlavors.isEmpty {
                FlowLayout(spacing: 7) {
                    ForEach(flavorDNA.topFlavors, id: \.note.key) { item in
                        FlavorChipView(flavor: item.note)
                    }
                }
                .padding(.top, 4)
            }
        }
        .coffeeCard(padding: 15, cornerRadius: 20)
    }

    // MARK: - Swift Charts Brew Method Distribution

    private var brewDistributionChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("饮品品类偏好")
                .font(CoffeeTheme.cardTitle(16))
                .foregroundStyle(CoffeeTheme.textPrimary)

            Chart(brewChartData, id: \.name) { item in
                BarMark(
                    x: .value("杯数", item.count),
                    y: .value("品类", item.name)
                )
                .foregroundStyle(CoffeeTheme.roastAccent.gradient)
                .cornerRadius(6)
                .annotation(position: .trailing) {
                    Text("\(item.count)杯")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(max(110, brewChartData.count * 34)))
        }
        .coffeeCard(padding: 15, cornerRadius: 20)
    }

    // MARK: - 12 Passport Milestone Badges

    private var badgesGridCard: some View {
        let unlockedCount = badges.filter(\.isUnlocked).count
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("咖啡护照徽章")
                    .font(CoffeeTheme.cardTitle(16))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Text("已解锁 \(unlockedCount) / \(badges.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.roastAccent)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(badges) { item in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(item.isUnlocked ? Color(hex: item.definition.accentHex).opacity(0.16) : CoffeeTheme.surfaceSecondary)
                                .frame(width: 48, height: 48)
                                .overlay(
                                    Circle()
                                        .trim(from: 0, to: item.progress)
                                        .stroke(
                                            item.isUnlocked ? Color(hex: item.definition.accentHex) : CoffeeTheme.borderSubtle,
                                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                )
                            Image(systemName: item.definition.sfSymbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(item.isUnlocked ? Color(hex: item.definition.accentHex) : CoffeeTheme.textSecondary.opacity(0.45))
                        }

                        Text(item.definition.title)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(item.isUnlocked ? CoffeeTheme.textPrimary : CoffeeTheme.textSecondary)
                            .lineLimit(1)

                        Text("\(min(item.currentValue, item.definition.targetValue))/\(item.definition.targetValue)")
                            .font(CoffeeTheme.receiptMono(10))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 4)
                    .background(CoffeeTheme.canvas.opacity(0.65))
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .opacity(item.isUnlocked ? 1.0 : 0.72)
                }
            }
        }
        .coffeeCard(padding: 15, cornerRadius: 20)
    }

    // MARK: - City Drill-Down Archive Sheet

    private func cityDetailSheet(_ summary: CityFootprintSummary) -> some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("我的 \(summary.city) 咖啡档案")
                                .font(CoffeeTheme.editorialTitle(22))
                            Text("探访 \(summary.shopCount) 家独立咖啡馆 · 共计 \(summary.visitCount) 次打卡")
                                .font(.system(size: 13))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)

                    Button {
                        selectedCitySummary = nil
                        onFocusCityOnMap(summary.spots)
                    } label: {
                        Label("在地图上查看 \(summary.city) 全部足迹", systemImage: "map.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }
                }

                Section("已点亮咖啡馆") {
                    ForEach(summary.spots) { spot in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(spot.name)
                                    .font(.system(size: 14, weight: .semibold))
                                Text(spot.district.isEmpty ? spot.localizedAddress : spot.district)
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
            .navigationTitle(summary.city)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { selectedCitySummary = nil }
                }
            }
        }
    }
}
