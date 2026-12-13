import MapKit
import SwiftData
import SwiftUI

/// Tab 1: Xiaohongshu-inspired decluttered Photo-Pin Coffee Map with horizontal carousel & Citywalk overlay.
struct ExploreMapView: View {
    let locationManager: LocationManager

    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState

    @Query(sort: \CafeSpot.updatedAt, order: .reverse) private var spots: [CafeSpot]
    @Query(sort: \CafeTag.displayName) private var allTags: [CafeTag]
    @Query(sort: \CitywalkRoute.createdAt, order: .reverse) private var routes: [CitywalkRoute]

    // Start centered on the user's real live GPS location (zero hardcoded cities)
    @State private var cameraPosition: MapCameraPosition = .userLocation(followsHeading: false, fallback: .automatic)
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var hasCenteredOnInitialLocation = false

    @State private var filterCriteria = MapFilterCriteria()
    @State private var discoveredCafes: [DiscoveredCafe] = []
    @State private var keywordDiscoveredCafes: [DiscoveredCafe] = []
    @State private var tileCache = SpatialTileCache()
    @State private var autoSearchTask: Task<Void, Never>?
    @State private var isSearchingArea = false
    @State private var showSearchAreaButton = false

    @State private var selectedNodeID: UUID?
    @State private var detailSpot: CafeSpot?
    @State private var isShowingSearchPage = false
    @State private var isShowingFilterSheet = false
    @State private var isShowingListSheet = false
    @State private var navigationTargetNode: MapCafeNode?

    private var savedNodes: [MapCafeNode] {
        spots.map { MapCafeNode.from(spot: $0) }
    }

    private var activeDiscoveredSource: [DiscoveredCafe] {
        filterCriteria.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? discoveredCafes
            : keywordDiscoveredCafes
    }

    private var mergedNodes: [MapCafeNode] {
        MapAnnotationMerger.merge(
            savedNodes: savedNodes,
            discovered: activeDiscoveredSource,
            criteria: filterCriteria
        )
    }

    private var viewportNodes: [MapCafeNode] {
        MapAnnotationMerger.visibleNodes(
            from: mergedNodes,
            in: visibleRegion,
            alwaysInclude: selectedNodeID,
            paddingFactor: 1.25
        )
    }

    private var isZoomedTooFarForAutoSearch: Bool {
        guard let span = visibleRegion?.span else { return false }
        return span.latitudeDelta > 0.16
    }

    private var showStreetLevelNames: Bool {
        guard let span = visibleRegion?.span else { return true }
        return span.latitudeDelta <= 0.018
    }

    private var displayAnnotations: [MapDisplayAnnotation] {
        let span = visibleRegion?.span ?? MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
        return MapAnnotationMerger.cluster(
            nodes: mergedNodes,
            visibleRegion: visibleRegion,
            regionSpan: span,
            selectedID: selectedNodeID
        )
    }

    private var activeWalkRoute: CitywalkRoute? {
        guard let id = appState.activeCitywalkRouteID else { return nil }
        return routes.first { $0.id == id }
    }

    private var collectedCities: [(name: String, coord: CLLocationCoordinate2D)] {
        let grouped = Dictionary(grouping: spots.filter { !$0.city.isEmpty }) { $0.city }
        return grouped.map { city, citySpots in
            let lat = citySpots.reduce(0.0) { $0 + $1.latitude } / Double(citySpots.count)
            let lon = citySpots.reduce(0.0) { $0 + $1.longitude } / Double(citySpots.count)
            return (city, CLLocationCoordinate2D(latitude: lat, longitude: lon))
        }
        .sorted { $0.name < $1.name }
    }

    private let quickFilterTags: [(key: String, title: String, symbol: String)] = [
        ("brew.pourover", "手冲", "drop.fill"),
        ("brew.special", "特调", "sparkles"),
        ("space.outlets", "有插座", "powerplug.fill"),
        ("friendly.pet", "宠物友好", "pawprint.fill"),
        ("roast.light", "浅烘", "sun.max.fill"),
        ("space.quiet", "适合办公", "laptopcomputer")
    ]

    var body: some View {
        ZStack(alignment: .top) {
            mapCanvas

            // Top floating search bar + specialty filter chip rail
            VStack(spacing: 8) {
                topSearchBar
                quickFilterRail

                if locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted {
                    locationDeniedBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if isSearchingArea || showSearchAreaButton {
                    searchAreaButton
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else if isZoomedTooFarForAutoSearch && filterCriteria.searchText.isEmpty {
                    Text("放大地图自动发现该区域咖啡馆")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        .transition(.opacity)
                }
            }
            .padding(.top, 6)

            // Right floating map tools (Recenter, + Check-in) cleanly above bottom card
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    floatingRightControls
                }
                .padding(.trailing, 14)
                .padding(.bottom, selectedNodeID != nil || activeWalkRoute != nil ? 186 : 82)
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selectedNodeID != nil)
            }

            // Bottom overlay: Active Citywalk OR Compact Bottom Carousel OR Peek Summary Bar
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                bottomOverlay
                    .padding(.bottom, 6)
            }
        }
        .sheet(isPresented: $isShowingSearchPage) {
            CafeSearchSheet(
                savedSpots: spots,
                cachedDiscovered: discoveredCafes,
                locationManager: locationManager,
                fallbackCenter: visibleRegion?.center,
                onSelectSavedSpot: { spot in
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedNodeID = spot.id
                    }
                    animateCamera(to: spot.coordinate, keepSpan: false, offsetForBottomCard: true)
                },
                onSelectDiscovered: { cafe in
                    mergeIntoCityCache([cafe], near: cafe.coordinate)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedNodeID = cafe.id
                    }
                    animateCamera(to: cafe.coordinate, keepSpan: false, offsetForBottomCard: true)
                },
                onQuickCheckInDiscovered: { cafe in
                    mergeIntoCityCache([cafe], near: cafe.coordinate)
                    let node = MapCafeNode.from(discovered: cafe)
                    let spot = resolveOrCreateSpot(for: node)
                    appState.checkInContext = CheckInLaunchContext(preselectedSpot: spot)
                }
            )
        }
        .sheet(isPresented: $isShowingFilterSheet) {
            FilterSheetView(
                criteria: $filterCriteria,
                allTags: allTags,
                matchedCount: mergedNodes.count
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isShowingListSheet) {
            nearbyListSheet
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $detailSpot) { spot in
            CafeDetailSheet(spot: spot, locationManager: locationManager)
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "选择导航方式",
            isPresented: Binding(
                get: { navigationTargetNode != nil },
                set: { if !$0 { navigationTargetNode = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = navigationTargetNode {
                ForEach(ExternalNavigationService.availableApps()) { app in
                    Button(app.title) {
                        ExternalNavigationService.openNavigation(
                            to: target.name,
                            coordinate: target.coordinate,
                            via: app
                        )
                    }
                }
                Button("复制地址") {
                    UIPasteboard.general.string = target.address
                    HapticsManager.shared.success()
                }
            }
            Button("取消", role: .cancel) {}
        }
        .onChange(of: selectedNodeID) { _, newID in
            if let newID, let node = mergedNodes.first(where: { $0.id == newID }) {
                animateCamera(to: node.coordinate, keepSpan: true, offsetForBottomCard: true)
            }
        }
        .onChange(of: appState.pendingMapRegion?.center.latitude) { _, _ in
            consumePendingMapFocus()
        }
        .onChange(of: locationManager.currentLocation) { _, newLocation in
            guard let newLocation, !hasCenteredOnInitialLocation, appState.pendingMapRegion == nil else { return }
            centerAndDiscover(around: newLocation.coordinate)
        }
        .onAppear {
            locationManager.requestPermissionIfNeeded()
            consumePendingMapFocus()
            if let loc = locationManager.currentLocation, !hasCenteredOnInitialLocation, appState.pendingMapRegion == nil {
                centerAndDiscover(around: loc.coordinate)
            }
        }
    }

    // MARK: - MapKit Canvas (Decluttered Style + Photo Pins + Citywalk Polylines)

    private var mapCanvas: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            // Active Citywalk route walking polylines
            ForEach(Array(appState.activeCitywalkPolylines.enumerated()), id: \.offset) { _, coords in
                if coords.count >= 2 {
                    MapPolyline(coordinates: coords)
                        .stroke(CoffeeTheme.caramel, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
            }

            // Photo-thumbnail Pins & Photo-Stack Clusters
            ForEach(displayAnnotations) { item in
                switch item.content {
                case .single(let node):
                    Annotation("", coordinate: node.coordinate, anchor: .bottom) {
                        Button {
                            HapticsManager.shared.selection()
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                selectedNodeID = node.id
                            }
                        } label: {
                            CafeMapPinView(
                                node: node,
                                isSelected: selectedNodeID == node.id,
                                showDetailName: showStreetLevelNames
                            )
                        }
                        .buttonStyle(.plain)
                    }

                case .cluster(let payload):
                    Annotation("", coordinate: item.coordinate, anchor: .center) {
                        Button {
                            HapticsManager.shared.lightTap()
                            withAnimation(.easeInOut(duration: 0.45)) {
                                cameraPosition = .region(
                                    MKCoordinateRegion(
                                        center: item.coordinate,
                                        span: MKCoordinateSpan(latitudeDelta: payload.spanLat, longitudeDelta: payload.spanLon)
                                    )
                                )
                            }
                        } label: {
                            ClusterPinAnnotationView(payload: payload)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {
            MapCompass()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            let newRegion = context.region
            visibleRegion = newRegion

            let query = filterCriteria.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !query.isEmpty {
                withAnimation(.easeOut(duration: 0.2)) {
                    showSearchAreaButton = true
                }
                return
            }

            // Auto-discover cafes in new uncached geographic tiles with 500ms debounce
            scheduleAutoTileDiscovery(for: newRegion)
        }
        .ignoresSafeArea(edges: .top)
    }

    // MARK: - Top Floating Controls

    private var topSearchBar: some View {
        HStack(spacing: 10) {
            Button {
                HapticsManager.shared.lightTap()
                isShowingSearchPage = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)

                    Text(
                        locationManager.currentCity.isEmpty
                            ? "搜当前城市咖啡馆、街区或标签..."
                            : "在\(locationManager.currentCity)搜咖啡馆、街区或标签..."
                    )
                    .font(.system(size: 14))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                    .lineLimit(1)

                    Spacer(minLength: 4)

                    if !locationManager.currentCity.isEmpty {
                        Text(locationManager.currentCity)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(CoffeeTheme.surfaceSecondary.opacity(0.9))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7)
                )
                .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
            }
            .buttonStyle(.plain)

            // Layer switcher menu
            Menu {
                ForEach(MapLayerMode.allCases) { mode in
                    Button {
                        HapticsManager.shared.lightTap()
                        filterCriteria.layerMode = mode
                    } label: {
                        Label(
                            mode.title,
                            systemImage: filterCriteria.layerMode == mode ? "checkmark" : mode.sfSymbol
                        )
                    }
                }
                if !collectedCities.isEmpty {
                    Divider()
                    Menu("我的足迹城市") {
                        ForEach(collectedCities, id: \.name) { city in
                            Button(city.name) {
                                HapticsManager.shared.selection()
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    cameraPosition = .region(
                                        MKCoordinateRegion(
                                            center: city.coord,
                                            span: MKCoordinateSpan(latitudeDelta: 0.045, longitudeDelta: 0.045)
                                        )
                                    )
                                }
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: filterCriteria.layerMode == .allVisible ? "square.3.layers.3d" : filterCriteria.layerMode.sfSymbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(filterCriteria.layerMode == .allVisible ? CoffeeTheme.textPrimary : CoffeeTheme.roastAccent)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
                    .shadow(color: Color.black.opacity(0.08), radius: 8, y: 3)
            }
        }
        .padding(.horizontal, 14)
    }

    private var quickFilterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                // Multi-facet filter button
                Button {
                    HapticsManager.shared.lightTap()
                    isShowingFilterSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12, weight: .semibold))
                        Text(filterCriteria.activeFilterCount > 0 ? "筛选 \(filterCriteria.activeFilterCount)" : "筛选")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .foregroundStyle(filterCriteria.activeFilterCount > 0 ? .white : CoffeeTheme.textPrimary)
                    .background(filterCriteria.activeFilterCount > 0 ? CoffeeTheme.roastAccent : CoffeeTheme.surface.opacity(0.92))
                    .clipShape(Capsule())
                    .shadow(color: Color.black.opacity(0.07), radius: 5, y: 2)
                }
                .buttonStyle(.plain)

                // Open now pill
                quickMapChip(
                    title: "营业中",
                    symbol: "clock.fill",
                    selected: filterCriteria.openNowOnly,
                    accent: CoffeeTheme.openGreen
                ) {
                    filterCriteria.openNowOnly.toggle()
                }

                // Wishlist pill
                quickMapChip(
                    title: "想去",
                    symbol: "bookmark.fill",
                    selected: filterCriteria.wishlistOnly,
                    accent: CoffeeTheme.caramel
                ) {
                    filterCriteria.wishlistOnly.toggle()
                    if filterCriteria.wishlistOnly { filterCriteria.visitedOnly = false }
                }

                // Specialty coffee quick tags
                ForEach(quickFilterTags, id: \.key) { item in
                    let isOn = filterCriteria.selectedTagKeys.contains(item.key)
                    quickMapChip(title: item.title, symbol: item.symbol, selected: isOn, accent: CoffeeTheme.roastAccent) {
                        if isOn {
                            filterCriteria.selectedTagKeys.remove(item.key)
                        } else {
                            filterCriteria.selectedTagKeys.insert(item.key)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
        }
    }

    private func quickMapChip(title: String, symbol: String, selected: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.shared.lightTap()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? .white : CoffeeTheme.textPrimary)
            .background(selected ? accent : CoffeeTheme.surface.opacity(0.92))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(selected ? accent : CoffeeTheme.borderSubtle.opacity(0.5), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
    }

    private var locationDeniedBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "location.slash.fill")
                .font(.system(size: 12))
                .foregroundStyle(CoffeeTheme.caramel)
            Text("未开启定位权限，开启后自动发现当前城市咖啡馆")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CoffeeTheme.textPrimary)
            Spacer(minLength: 4)
            Button("去开启") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(CoffeeTheme.roastAccent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(CoffeeTheme.borderSubtle.opacity(0.7), lineWidth: 0.6))
        .padding(.horizontal, 14)
    }

    private var searchAreaButton: some View {
        Button {
            HapticsManager.shared.lightTap()
            Task { await searchVisibleArea() }
        } label: {
            HStack(spacing: 6) {
                if isSearchingArea {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(CoffeeTheme.roastAccent)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                }
                Text(isSearchingArea ? "搜索周边咖啡馆中..." : "搜索此区域")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(CoffeeTheme.roastAccent)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(CoffeeTheme.surface.opacity(0.96))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.6))
            .shadow(color: Color.black.opacity(0.1), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Right Floating Action Column

    private var floatingRightControls: some View {
        VStack(spacing: 10) {
            // Recenter to user GPS & refresh nearby cafes
            Button {
                HapticsManager.shared.lightTap()
                locationManager.requestPermissionIfNeeded()
                if let loc = locationManager.currentLocation {
                    centerAndDiscover(around: loc.coordinate)
                } else {
                    cameraPosition = .userLocation(followsHeading: false, fallback: .automatic)
                    locationManager.refreshOnce()
                }
            } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
                    .shadow(color: Color.black.opacity(0.1), radius: 8, y: 3)
            }

            // Global Floating + Check-In Primary Pill
            Button {
                HapticsManager.shared.mediumTap()
                let targetSpot: CafeSpot? = selectedNodeID.flatMap { id in
                    if let saved = spots.first(where: { $0.id == id }) {
                        return saved
                    }
                    if let node = mergedNodes.first(where: { $0.id == id }) {
                        return resolveOrCreateSpot(for: node)
                    }
                    return nil
                }
                appState.checkInContext = CheckInLaunchContext(preselectedSpot: targetSpot)
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                    Text("打卡")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(CoffeeTheme.roastAccent)
                .clipShape(Circle())
                .shadow(color: CoffeeTheme.roastAccent.opacity(0.42), radius: 10, y: 5)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Overlay (Citywalk / Carousel / Peek Summary)

    @ViewBuilder
    private var bottomOverlay: some View {
        if let activeWalkRoute {
            CitywalkWalkOverlay(
                route: activeWalkRoute,
                locationManager: locationManager,
                onCheckInStop: { stop in
                    if let spot = stop.spot {
                        appState.checkInContext = CheckInLaunchContext(
                            preselectedSpot: spot,
                            linkedCitywalkStopID: stop.id
                        )
                    }
                },
                onNavigateStop: { stop in
                    if let spot = stop.spot {
                        navigationTargetNode = MapCafeNode.from(spot: spot)
                    }
                },
                onSkipStop: { stop in
                    stop.stopStatus = .skipped
                    try? context.save()
                    HapticsManager.shared.lightTap()
                    if activeWalkRoute.nextPendingStop == nil {
                        appState.finishCitywalk(activeWalkRoute, context: context)
                    }
                },
                onEndWalk: {
                    appState.finishCitywalk(activeWalkRoute, context: context)
                }
            )
            .padding(.horizontal, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if selectedNodeID != nil && !viewportNodes.isEmpty {
            MapCarouselView(
                nodes: viewportNodes,
                selectedNodeID: $selectedNodeID,
                locationManager: locationManager,
                onTapDetail: { node in
                    detailSpot = resolveOrCreateSpot(for: node)
                },
                onToggleWishlist: { node in
                    let spot = resolveOrCreateSpot(for: node)
                    spot.userStatus = spot.userStatus == .wishlist ? (spot.visitCount > 0 ? .visited : .none) : .wishlist
                    spot.updatedAt = Date()
                    try? context.save()
                },
                onCheckIn: { node in
                    let spot = resolveOrCreateSpot(for: node)
                    appState.checkInContext = CheckInLaunchContext(preselectedSpot: spot)
                },
                onNavigate: { node in
                    navigationTargetNode = node
                },
                onDismiss: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        selectedNodeID = nil
                    }
                }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            // Compact Peek Summary Pill
            Button {
                HapticsManager.shared.lightTap()
                isShowingListSheet = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(viewportNodes.isEmpty
                             ? (isSearchingArea ? "正在自动发现周边咖啡馆..." : "滑动地图自动探索周边咖啡馆")
                             : "当前视野发现 \(viewportNodes.count) 家咖啡馆")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                        Text(viewportNodes.isEmpty ? "放大或移动地图将自动加载附近门店" : "轻点地图气泡看详情 · 点此展开列表")
                            .font(.system(size: 11))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(CoffeeTheme.surface.opacity(0.96))
                .clipShape(.rect(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(CoffeeTheme.borderSubtle.opacity(0.8), lineWidth: 0.7)
                )
                .shadow(color: Color.black.opacity(0.1), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
        }
    }

    // MARK: - Expandable Nearby List Sheet

    private var nearbyListSheet: some View {
        NavigationStack {
            Group {
                if mergedNodes.isEmpty {
                    CoffeeEmptyStateView(
                        sfSymbol: "line.3.horizontal.decrease.circle",
                        title: "你的私藏里暂未找到完全匹配的店",
                        message: "可以放宽部分筛选条件，或点下方重置探索全部咖啡馆。",
                        actionTitle: "重置全部筛选"
                    ) {
                        filterCriteria.reset()
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(viewportNodes.isEmpty ? mergedNodes : viewportNodes) { node in
                                Button {
                                    isShowingListSheet = false
                                    detailSpot = resolveOrCreateSpot(for: node)
                                } label: {
                                    HStack(spacing: 12) {
                                        if let img = ThumbnailCache.shared.image(forKey: node.id.uuidString, data: node.thumbnailData) {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 60, height: 60)
                                                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                                        } else {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .fill(CoffeeTheme.surfaceSecondary)
                                                Image(systemName: node.userStatus == .wishlist ? "bookmark.fill" : "cup.and.saucer")
                                                    .foregroundStyle(node.userStatus == .wishlist ? CoffeeTheme.caramel : CoffeeTheme.roastAccent)
                                            }
                                            .frame(width: 60, height: 60)
                                        }

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(node.name)
                                                    .font(CoffeeTheme.cardTitle(15))
                                                    .foregroundStyle(CoffeeTheme.textPrimary)
                                                    .lineLimit(1)
                                                Spacer()
                                                if let rating = node.averageRating {
                                                    ScoreBadgePill(score: rating, compact: true)
                                                }
                                            }
                                            Text("\(node.city)\(node.district.isEmpty ? "" : " · \(node.district)") · \(node.isOpenNow ? "营业中" : "休息中")")
                                                .font(.system(size: 12))
                                                .foregroundStyle(CoffeeTheme.textSecondary)
                                            if !node.tagNames.isEmpty {
                                                Text(node.tagNames.prefix(4).joined(separator: " · "))
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    .coffeeCard(padding: 12, cornerRadius: 16)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle("附近符合条件（\(viewportNodes.isEmpty ? mergedNodes.count : viewportNodes.count)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { isShowingListSheet = false }
                }
            }
        }
    }

    // MARK: - Actions & Helpers

    private func centerAndDiscover(around coord: CLLocationCoordinate2D) {
        hasCenteredOnInitialLocation = true
        let region = MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
        )
        visibleRegion = region
        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .region(region)
        }
        Task {
            await searchArea(in: region)
        }
    }

    private func searchVisibleArea() async {
        let targetRegion: MKCoordinateRegion
        if let visibleRegion {
            targetRegion = visibleRegion
        } else if let loc = locationManager.currentLocation {
            targetRegion = MKCoordinateRegion(
                center: loc.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
            )
        } else {
            return
        }
        await searchArea(in: targetRegion)
    }

    private func scheduleAutoTileDiscovery(for region: MKCoordinateRegion) {
        autoSearchTask?.cancel()

        // Skip auto-search when zoomed way out to province/country level
        guard region.span.latitudeDelta <= 0.16 else { return }

        // If every tile overlapping the visible map is already cached within TTL, do 0 network requests!
        let uncached = tileCache.uncachedTiles(covering: region, maxTiles: 4)
        guard !uncached.isEmpty else { return }

        autoSearchTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await fetchUncachedTiles(uncached, in: region)
        }
    }

    private func fetchUncachedTiles(_ tiles: [GeoTileKey], in region: MKCoordinateRegion) async {
        guard !tiles.isEmpty else { return }
        isSearchingArea = true
        let found = await MapSearchService.searchTiles(tiles, fallbackRegion: region)
        guard !Task.isCancelled else {
            isSearchingArea = false
            return
        }

        tileCache.markSearched(tiles)
        mergeIntoCityCache(found, near: region.center)
        isSearchingArea = false
    }

    private func mergeIntoCityCache(_ found: [DiscoveredCafe], near center: CLLocationCoordinate2D) {
        var combined = MapSearchService.deduplicateDiscovered(discoveredCafes + found)
        if combined.count > 500 {
            let centerLoc = CLLocation(latitude: center.latitude, longitude: center.longitude)
            combined.sort {
                centerLoc.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) <
                centerLoc.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
            }
            combined = Array(combined.prefix(500))
        }
        discoveredCafes = combined
    }

    private func searchArea(in region: MKCoordinateRegion) async {
        autoSearchTask?.cancel()
        let query = filterCriteria.searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        if query.isEmpty {
            let uncached = tileCache.uncachedTiles(covering: region, maxTiles: 4)
            if uncached.isEmpty {
                withAnimation { showSearchAreaButton = false }
                return
            }
            await fetchUncachedTiles(uncached, in: region)
        } else {
            isSearchingArea = true
            let found = await MapSearchService.searchCafes(in: region, query: query)
            keywordDiscoveredCafes = found
            isSearchingArea = false
        }
        withAnimation { showSearchAreaButton = false }
    }

    private func resolveOrCreateSpot(for node: MapCafeNode) -> CafeSpot {
        if let spotID = node.spotID, let existing = spots.first(where: { $0.id == spotID }) {
            return existing
        }
        // Promote discovered MapKit POI into SwiftData CafeSpot on first user interaction
        let created = CafeSpot(
            id: node.id,
            mapItemIdentifier: node.mapItemIdentifier,
            name: node.name,
            localizedAddress: node.address,
            city: node.city,
            district: node.district,
            countryCode: node.discoveredCafe?.countryCode ?? "CN",
            latitude: node.latitude,
            longitude: node.longitude,
            coordinateSource: .appleMapKit,
            userStatus: .none,
            businessStatus: .active,
            estimatedAvgPrice: node.estimatedAvgPrice,
            currencyCode: node.currencyCode
        )
        created.phoneNumber = node.discoveredCafe?.phoneNumber
        created.websiteURL = node.discoveredCafe?.websiteURL
        context.insert(created)
        try? context.save()
        return created
    }

    private func animateCamera(
        to coord: CLLocationCoordinate2D,
        keepSpan: Bool,
        offsetForBottomCard: Bool = false
    ) {
        let currentDelta = visibleRegion?.span.latitudeDelta ?? 0.025
        let span = keepSpan
            ? MKCoordinateSpan(
                latitudeDelta: min(currentDelta, 0.03),
                longitudeDelta: min(currentDelta, 0.03)
            )
            : MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)

        // Shift camera slightly south so the selected cafe pin sits comfortably above the bottom card
        let targetCenter = offsetForBottomCard
            ? CLLocationCoordinate2D(
                latitude: coord.latitude - span.latitudeDelta * 0.16,
                longitude: coord.longitude
            )
            : coord

        withAnimation(.easeInOut(duration: 0.38)) {
            cameraPosition = .region(MKCoordinateRegion(center: targetCenter, span: span))
        }
    }

    private func consumePendingMapFocus() {
        if let region = appState.pendingMapRegion {
            withAnimation(.easeInOut(duration: 0.45)) {
                cameraPosition = .region(region)
            }
            appState.pendingMapRegion = nil
        }
        if let targetID = appState.pendingSelectedSpotID {
            selectedNodeID = targetID
            appState.pendingSelectedSpotID = nil
        }
    }
}
