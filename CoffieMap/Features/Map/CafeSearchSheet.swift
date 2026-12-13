import CoreLocation
import MapKit
import SwiftData
import SwiftUI

/// Dedicated current-city-scoped Coffee Search Page with search history, quick chips, and live MapKit results.
struct CafeSearchSheet: View {
    let savedSpots: [CafeSpot]
    let cachedDiscovered: [DiscoveredCafe]
    let locationManager: LocationManager
    let fallbackCenter: CLLocationCoordinate2D?
    let onSelectSavedSpot: (CafeSpot) -> Void
    let onSelectDiscovered: (DiscoveredCafe) -> Void
    let onQuickCheckInDiscovered: (DiscoveredCafe) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var queryText: String = ""
    @State private var liveResults: [DiscoveredCafe] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var recentQueries: [String] = []
    @State private var fallbackCityName: String = ""
    @FocusState private var isSearchFocused: Bool

    private static let recentHistoryKey = "com.kay.coffiemap.recentSearchQueries.v1"

    private let hotCoffeeKeywords: [String] = [
        "手冲咖啡", "独立咖啡馆", "创意特调", "精品烘焙",
        "安静办公咖啡", "Dirty", "冷萃", "Manner"
    ]

    private var activeCityName: String {
        if !locationManager.currentCity.isEmpty {
            return locationManager.currentCity
        }
        if !fallbackCityName.isEmpty {
            return fallbackCityName
        }
        return "当前区域"
    }

    private var activeCityCenter: CLLocationCoordinate2D? {
        locationManager.currentLocation?.coordinate ?? fallbackCenter
    }

    private var trimmedQuery: String {
        queryText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Saved/visited/wishlist cafes in the current city matching the query.
    private var matchingSavedInCity: [CafeSpot] {
        let normCity = MapSearchService.normalizeCityName(activeCityName)
        let inCity = savedSpots.filter { spot in
            guard spot.businessStatus != .permanentlyClosed else { return false }
            if !normCity.isEmpty && activeCityName != "当前区域" && !spot.city.isEmpty {
                let spotCity = MapSearchService.normalizeCityName(spot.city)
                if !spotCity.localizedCaseInsensitiveContains(normCity) &&
                   !normCity.localizedCaseInsensitiveContains(spotCity) {
                    return false
                }
            }
            return true
        }

        guard !trimmedQuery.isEmpty else { return Array(inCity.prefix(6)) }
        return inCity.filter { spot in
            let tags = spot.sortedTags.map(\.displayName).joined(separator: " ")
            let haystack = "\(spot.name) \(spot.district) \(spot.localizedAddress) \(tags) \(spot.personalNote)"
            return haystack.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    /// Live discovered results excluding ones already shown in `matchingSavedInCity`.
    private var deduplicatedLiveResults: [DiscoveredCafe] {
        let savedNodes = matchingSavedInCity.map { MapCafeNode.from(spot: $0) }
        return liveResults.filter { candidate in
            !savedNodes.contains { MapAnnotationMerger.isDuplicate(existing: $0, candidate: candidate) }
        }
    }

    /// Nearby cached cafes in the current city for quick browsing before typing.
    private var nearbyCachedInCity: [DiscoveredCafe] {
        guard let center = activeCityCenter else { return Array(cachedDiscovered.prefix(8)) }
        let scoped = MapSearchService.filterToCity(
            cachedDiscovered,
            cityName: activeCityName == "当前区域" ? "" : activeCityName,
            cityCenter: center
        )
        return Array(scoped.prefix(10))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchHeaderBar
                cityScopeStrip

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if trimmedQuery.isEmpty {
                            emptyQueryDiscoveryContent
                        } else {
                            activeSearchResultsContent
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 28)
                }
            }
            .background(CoffeeTheme.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                loadRecentQueries()
                isSearchFocused = true
                Task { await resolveFallbackCityIfNeeded() }
            }
            .onChange(of: queryText) { _, _ in
                scheduleLiveSearch()
            }
        }
    }

    // MARK: - Header & City Scope Pill

    private var searchHeaderBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.textSecondary)

                TextField("在\(activeCityName)搜索咖啡馆、街区或标签...", text: $queryText)
                    .font(.system(size: 15))
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        commitSearchHistory(trimmedQuery)
                        runImmediateSearch()
                    }

                if !queryText.isEmpty {
                    Button {
                        queryText = ""
                        liveResults = []
                        isSearchFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(CoffeeTheme.surface)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.8))

            Button("取消") {
                HapticsManager.shared.lightTap()
                dismiss()
            }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(CoffeeTheme.textPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var cityScopeStrip: some View {
        HStack(spacing: 6) {
            Image(systemName: "location.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CoffeeTheme.roastAccent)
            Text("当前限定范围：\(activeCityName)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CoffeeTheme.textPrimary)
            Spacer()
            Text("仅展示本城咖啡馆")
                .font(.system(size: 11))
                .foregroundStyle(CoffeeTheme.textSecondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(CoffeeTheme.surfaceSecondary.opacity(0.75))
    }

    // MARK: - Empty Query State (History + Quick Chips + Nearby Cached)

    private var emptyQueryDiscoveryContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !recentQueries.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("最近搜索")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                        Spacer()
                        Button("清空") {
                            HapticsManager.shared.lightTap()
                            recentQueries = []
                            UserDefaults.standard.removeObject(forKey: Self.recentHistoryKey)
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    }

                    FlowLayout(spacing: 8) {
                        ForEach(recentQueries, id: \.self) { term in
                            SpecialtyChipView(title: term, sfSymbol: "clock.arrow.circlepath") {
                                queryText = term
                                isSearchFocused = false
                                runImmediateSearch()
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("在\(activeCityName)热门搜索")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textSecondary)

                FlowLayout(spacing: 8) {
                    ForEach(hotCoffeeKeywords, id: \.self) { keyword in
                        SpecialtyChipView(title: keyword, sfSymbol: "sparkles") {
                            queryText = keyword
                            commitSearchHistory(keyword)
                            isSearchFocused = false
                            runImmediateSearch()
                        }
                    }
                }
            }

            if !matchingSavedInCity.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("我的\(activeCityName)私藏")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)

                    VStack(spacing: 8) {
                        ForEach(matchingSavedInCity) { spot in
                            savedSpotRow(spot)
                        }
                    }
                }
            }

            if !nearbyCachedInCity.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("附近发现的好店")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)

                    VStack(spacing: 8) {
                        ForEach(nearbyCachedInCity) { cafe in
                            discoveredCafeRow(cafe)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Active Search Results

    private var activeSearchResultsContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !matchingSavedInCity.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("我的地图中（\(matchingSavedInCity.count)）")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    VStack(spacing: 8) {
                        ForEach(matchingSavedInCity) { spot in
                            savedSpotRow(spot)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(activeCityName)搜索结果")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    Spacer()
                    if isSearching {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text("搜索中...")
                                .font(.system(size: 11))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                    }
                }

                if !isSearching && deduplicatedLiveResults.isEmpty && matchingSavedInCity.isEmpty {
                    CoffeeEmptyStateView(
                        sfSymbol: "magnifyingglass",
                        title: "在\(activeCityName)暂未找到「\(trimmedQuery)」",
                        message: "可尝试换更简短的店名或街区名（当前搜索已严格限定在\(activeCityName)内）。"
                    )
                } else {
                    VStack(spacing: 8) {
                        ForEach(deduplicatedLiveResults) { cafe in
                            discoveredCafeRow(cafe)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Result Rows

    private func savedSpotRow(_ spot: CafeSpot) -> some View {
        Button {
            HapticsManager.shared.selection()
            commitSearchHistory(trimmedQuery)
            dismiss()
            onSelectSavedSpot(spot)
        } label: {
            HStack(spacing: 12) {
                if let thumb = spot.latestCoverThumbnailData, let img = UIImage(data: thumb) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(.rect(cornerRadius: 11, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(CoffeeTheme.surfaceSecondary)
                        Image(systemName: spot.userStatus == .wishlist ? "bookmark.fill" : "cup.and.saucer.fill")
                            .foregroundStyle(spot.userStatus == .wishlist ? CoffeeTheme.caramel : CoffeeTheme.roastAccent)
                    }
                    .frame(width: 48, height: 48)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(spot.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let rating = spot.averageRating {
                            ScoreBadgePill(score: rating, compact: true)
                        } else {
                            Text(spot.userStatus.displayName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(CoffeeTheme.caramel)
                        }
                    }
                    Text(spot.localizedAddress.isEmpty ? spot.regionSummary : spot.localizedAddress)
                        .font(.system(size: 12))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .lineLimit(1)
                    if let dist = locationManager.formattedDistanceAndWalk(to: spot.coordinate) {
                        Text(dist)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }
                }
            }
            .coffeeCard(padding: 11, cornerRadius: 15)
        }
        .buttonStyle(.plain)
    }

    private func discoveredCafeRow(_ cafe: DiscoveredCafe) -> some View {
        HStack(spacing: 12) {
            Button {
                HapticsManager.shared.selection()
                commitSearchHistory(trimmedQuery)
                dismiss()
                onSelectDiscovered(cafe)
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(CoffeeTheme.surfaceSecondary)
                            .frame(width: 40, height: 40)
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(cafe.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .lineLimit(1)
                        Text(cafe.address.isEmpty ? "\(cafe.city) \(cafe.district)" : cafe.address)
                            .font(.system(size: 12))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .lineLimit(1)
                        if let dist = locationManager.formattedDistanceAndWalk(to: cafe.coordinate) {
                            Text(dist)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(CoffeeTheme.roastAccent)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                HapticsManager.shared.mediumTap()
                commitSearchHistory(trimmedQuery)
                dismiss()
                onQuickCheckInDiscovered(cafe)
            } label: {
                Text("打卡")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(CoffeeTheme.roastAccent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .coffeeCard(padding: 11, cornerRadius: 15)
    }

    // MARK: - Debounced Live City Search & History

    private func scheduleLiveSearch() {
        searchTask?.cancel()
        let q = trimmedQuery
        guard !q.isEmpty else {
            liveResults = []
            isSearching = false
            return
        }

        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await performCitySearch(query: q)
        }
    }

    private func runImmediateSearch() {
        searchTask?.cancel()
        let q = trimmedQuery
        guard !q.isEmpty else { return }
        searchTask = Task {
            await performCitySearch(query: q)
        }
    }

    private func performCitySearch(query: String) async {
        guard let center = activeCityCenter else { return }
        isSearching = true
        let cityFilter = activeCityName == "当前区域" ? "" : activeCityName
        let hits = await MapSearchService.searchCafesInCity(
            query: query,
            cityName: cityFilter,
            cityCenter: center
        )
        guard !Task.isCancelled else { return }
        liveResults = hits
        isSearching = false
    }

    private func resolveFallbackCityIfNeeded() async {
        guard locationManager.currentCity.isEmpty, let center = fallbackCenter else { return }
        let loc = CLLocation(latitude: center.latitude, longitude: center.longitude)
        if #available(iOS 26.0, *) {
            if let req = MKReverseGeocodingRequest(location: loc),
               let item = try? await req.mapItems.first,
               let city = item.addressRepresentations?.cityName, !city.isEmpty {
                fallbackCityName = city
            }
        } else {
            if let placemark = try? await CLGeocoder().reverseGeocodeLocation(loc).first {
                fallbackCityName = placemark.locality ?? placemark.administrativeArea ?? ""
            }
        }
    }

    private func loadRecentQueries() {
        recentQueries = UserDefaults.standard.stringArray(forKey: Self.recentHistoryKey) ?? []
    }

    private func commitSearchHistory(_ term: String) {
        let cleaned = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        var updated = recentQueries.filter { $0 != cleaned }
        updated.insert(cleaned, at: 0)
        recentQueries = Array(updated.prefix(8))
        UserDefaults.standard.set(recentQueries, forKey: Self.recentHistoryKey)
    }
}
