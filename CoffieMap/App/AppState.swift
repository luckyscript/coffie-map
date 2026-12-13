import CoreLocation
import Foundation
import MapKit
import Observation
import SwiftData
import SwiftUI

enum MainTab: Int, CaseIterable, Identifiable {
    case map = 0
    case journal = 1
    case passport = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .map: "地图"
        case .journal: "手账"
        case .passport: "足迹"
        }
    }

    var sfSymbol: String {
        switch self {
        case .map: "map.fill"
        case .journal: "book.pages.fill"
        case .passport: "sparkles"
        }
    }
}

/// Share Studio input payload
enum ShareTarget: Identifiable {
    case checkIn(CheckInRecord)
    case citywalk(CitywalkRoute)
    case monthlyJar(year: Int, month: Int, checkIns: [CheckInRecord])

    var id: String {
        switch self {
        case .checkIn(let r): "checkin-\(r.id.uuidString)"
        case .citywalk(let w): "walk-\(w.id.uuidString)"
        case .monthlyJar(let y, let m, _): "jar-\(y)-\(m)"
        }
    }
}

/// Request context for opening CheckInEditorSheet
struct CheckInLaunchContext: Identifiable {
    let id = UUID()
    let preselectedSpot: CafeSpot?
    let editingRecord: CheckInRecord?
    let linkedCitywalkStopID: UUID?
    let focusDurationSeconds: Int?

    init(
        preselectedSpot: CafeSpot? = nil,
        editingRecord: CheckInRecord? = nil,
        linkedCitywalkStopID: UUID? = nil,
        focusDurationSeconds: Int? = nil
    ) {
        self.preselectedSpot = preselectedSpot
        self.editingRecord = editingRecord
        self.linkedCitywalkStopID = linkedCitywalkStopID
        self.focusDurationSeconds = focusDurationSeconds
    }
}

/// Global app-wide router & ephemeral interaction state.
@MainActor
@Observable
final class AppState {
    var selectedTab: MainTab = .map
    var appearanceMode: AppAppearanceMode = .system

    // Global modals
    var checkInContext: CheckInLaunchContext?
    var shareTarget: ShareTarget?
    var focusSpot: CafeSpot?
    var isSettingsPresented: Bool = false

    // Map focusing from external tabs (e.g., "在地图上查看此清单" or "从城市档案跳转")
    var pendingMapRegion: MKCoordinateRegion?
    var pendingSelectedSpotID: UUID?

    // Active Citywalk Walk Mode
    var activeCitywalkRouteID: UUID?
    var activeCitywalkPolylines: [[CLLocationCoordinate2D]] = []
    var completedWalkSummaryRoute: CitywalkRoute?

    // Celebratory banners & bean-drop trigger
    var latestCheckInForToast: CheckInRecord?
    var beanJarDropCounter: Int = 0
    var newlyUnlockedBadge: PassportBadgeDefinition?

    func focusMap(on spots: [CafeSpot], select firstSpotID: UUID? = nil) {
        guard !spots.isEmpty else { return }
        let lats = spots.map(\.latitude)
        let lons = spots.map(\.longitude)
        let minLat = lats.min() ?? 0
        let maxLat = lats.max() ?? 0
        let minLon = lons.min() ?? 0
        let maxLon = lons.max() ?? 0

        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLat - minLat) * 1.45, 0.018),
            longitudeDelta: max((maxLon - minLon) * 1.45, 0.018)
        )
        pendingMapRegion = MKCoordinateRegion(center: center, span: span)
        pendingSelectedSpotID = firstSpotID ?? spots.first?.id
        selectedTab = .map
    }

    func startCitywalk(_ route: CitywalkRoute, context: ModelContext) {
        route.status = .active
        if route.startedAt == nil {
            route.startedAt = Date()
        }
        try? context.save()

        activeCitywalkRouteID = route.id
        let stops = route.sortedStops.compactMap(\.spot)
        focusMap(on: stops, select: route.nextPendingStop?.spot?.id)

        Task {
            let points = stops.map { RoutePoint(id: $0.id, name: $0.name, latitude: $0.latitude, longitude: $0.longitude) }
            let computed = await RouteOptimizerService.computeWalkingPath(for: points)
            self.activeCitywalkPolylines = computed.polylines
            route.estimatedDistanceMeters = computed.totalDistanceMeters
            route.estimatedWalkingSeconds = computed.totalWalkingSeconds
            try? context.save()
        }
    }

    func finishCitywalk(_ route: CitywalkRoute, context: ModelContext) {
        route.status = .completed
        route.completedAt = Date()
        try? context.save()
        activeCitywalkRouteID = nil
        activeCitywalkPolylines = []
        completedWalkSummaryRoute = route
        HapticsManager.shared.success()
    }

    func notifyCheckInSaved(
        _ record: CheckInRecord,
        spots: [CafeSpot],
        checkIns: [CheckInRecord],
        routes: [CitywalkRoute],
        context: ModelContext
    ) {
        beanJarDropCounter += 1
        latestCheckInForToast = record
        HapticsManager.shared.success()

        // Advance active Citywalk stop if linked
        if let stopID = record.linkedCitywalkStopId,
           let routeID = activeCitywalkRouteID,
           let route = routes.first(where: { $0.id == routeID }),
           let stop = route.sortedStops.first(where: { $0.id == stopID }) {
            stop.stopStatus = .checkedIn
            stop.linkedCheckInId = record.id
            try? context.save()

            if route.nextPendingStop == nil {
                finishCitywalk(route, context: context)
            }
        }

        // Check milestone badge unlocks
        let unlocked = BadgeEngine.syncUnlockedBadges(
            spots: spots,
            checkIns: checkIns,
            routes: routes,
            context: context
        )
        if let firstBadge = unlocked.first {
            newlyUnlockedBadge = firstBadge
            Task {
                try? await Task.sleep(for: .seconds(4))
                if newlyUnlockedBadge?.key == firstBadge.key {
                    withAnimation { newlyUnlockedBadge = nil }
                }
            }
        }

        // Auto-dismiss check-in celebratory toast after 5s
        let recordID = record.id
        Task {
            try? await Task.sleep(for: .seconds(5))
            if latestCheckInForToast?.id == recordID {
                withAnimation { latestCheckInForToast = nil }
            }
        }
    }
}
