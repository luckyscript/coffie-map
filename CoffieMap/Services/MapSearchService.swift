import CoreLocation
import Foundation
import MapKit

/// Quantized geographic tile (~2km x 2km) used to avoid redundant MapKit searches when panning back over explored areas.
struct GeoTileKey: Hashable, Sendable {
    let latIndex: Int
    let lonIndex: Int

    static let tileDegrees: Double = 0.020

    static func key(for coordinate: CLLocationCoordinate2D) -> GeoTileKey {
        GeoTileKey(
            latIndex: Int(floor(coordinate.latitude / tileDegrees)),
            lonIndex: Int(floor(coordinate.longitude / tileDegrees))
        )
    }

    /// Returns the MKCoordinateRegion covering this tile with slight 12% border overlap so edge cafes are never missed.
    var region: MKCoordinateRegion {
        let centerLat = (Double(latIndex) + 0.5) * Self.tileDegrees
        let centerLon = (Double(lonIndex) + 0.5) * Self.tileDegrees
        let span = Self.tileDegrees * 1.12
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon),
            span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
        )
    }
}

/// Spatial tile cache preventing duplicate Apple MapKit POI queries during auto-pan exploration.
struct SpatialTileCache: Sendable {
    private var searchedAt: [GeoTileKey: Date] = [:]
    let ttlSeconds: TimeInterval

    init(ttlSeconds: TimeInterval = 15 * 60) {
        self.ttlSeconds = ttlSeconds
    }

    func isCached(_ key: GeoTileKey, now: Date = Date()) -> Bool {
        guard let timestamp = searchedAt[key] else { return false }
        return now.timeIntervalSince(timestamp) < ttlSeconds
    }

    /// Computes uncached geographic tiles overlapping `region`, ordered closest to center and capped to `maxTiles`.
    func uncachedTiles(
        covering region: MKCoordinateRegion,
        maxTiles: Int = 4,
        now: Date = Date()
    ) -> [GeoTileKey] {
        let halfLat = min(region.span.latitudeDelta / 2.0, GeoTileKey.tileDegrees * 0.9)
        let halfLon = min(region.span.longitudeDelta / 2.0, GeoTileKey.tileDegrees * 0.9)

        let minLatIdx = Int(floor((region.center.latitude - halfLat) / GeoTileKey.tileDegrees))
        let maxLatIdx = Int(floor((region.center.latitude + halfLat) / GeoTileKey.tileDegrees))
        let minLonIdx = Int(floor((region.center.longitude - halfLon) / GeoTileKey.tileDegrees))
        let maxLonIdx = Int(floor((region.center.longitude + halfLon) / GeoTileKey.tileDegrees))

        var candidates: [(key: GeoTileKey, distSq: Double)] = []
        for latIdx in minLatIdx...maxLatIdx {
            for lonIdx in minLonIdx...maxLonIdx {
                let key = GeoTileKey(latIndex: latIdx, lonIndex: lonIdx)
                guard !isCached(key, now: now) else { continue }
                let tileCenterLat = (Double(latIdx) + 0.5) * GeoTileKey.tileDegrees
                let tileCenterLon = (Double(lonIdx) + 0.5) * GeoTileKey.tileDegrees
                let dLat = tileCenterLat - region.center.latitude
                let dLon = tileCenterLon - region.center.longitude
                candidates.append((key, dLat * dLat + dLon * dLon))
            }
        }

        return candidates
            .sorted { $0.distSq < $1.distSq }
            .prefix(maxTiles)
            .map(\.key)
    }

    mutating func markSearched(_ tiles: [GeoTileKey], at date: Date = Date()) {
        for tile in tiles {
            searchedAt[tile] = date
        }
    }

    mutating func clear() {
        searchedAt.removeAll()
    }
}

/// Searches live Apple MapKit cafes globally (auto-uses AMap backend in China, Apple Maps abroad).
/// Supports tile-cached concurrent search to break past Apple MapKit's 25-item per-query ceiling cleanly.
enum MapSearchService {
    /// Searches only the specified uncached geographic tiles in parallel (1..4 tiles -> up to ~100 unique cafes).
    static func searchTiles(_ tiles: [GeoTileKey], fallbackRegion: MKCoordinateRegion? = nil) async -> [DiscoveredCafe] {
        guard !tiles.isEmpty else { return [] }

        var combined: [DiscoveredCafe] = []
        await withTaskGroup(of: [DiscoveredCafe].self) { group in
            for tile in tiles {
                group.addTask {
                    await fetchSinglePOIBatch(in: tile.region)
                }
            }
            for await batch in group {
                combined.append(contentsOf: batch)
            }
        }

        var deduped = deduplicateDiscovered(combined)

        // Supplement with a natural-language "咖啡" query if POI category tags are sparse in this area
        if deduped.count < 12, let fallbackRegion {
            let supplement = await fetchKeywordBatch(in: fallbackRegion, query: "咖啡")
            deduped = deduplicateDiscovered(deduped + supplement)
        }

        return deduped
    }

    /// Single fast MapKit request (used for quick check-in spot picking).
    static func searchCafes(
        in region: MKCoordinateRegion,
        query: String = ""
    ) async -> [DiscoveredCafe] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let pois = await fetchSinglePOIBatch(in: region)
            if !pois.isEmpty { return deduplicateDiscovered(pois) }
            return deduplicateDiscovered(await fetchKeywordBatch(in: region, query: "咖啡"))
        } else {
            return deduplicateDiscovered(await fetchKeywordBatch(in: region, query: trimmed))
        }
    }

    /// Searches cafes strictly scoped to the user's current city, filtering out cross-city hits and sorting by distance.
    static func searchCafesInCity(
        query: String,
        cityName: String,
        cityCenter: CLLocationCoordinate2D,
        maxDistanceMeters: Double = 45_000
    ) async -> [DiscoveredCafe] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let cityRegion = MKCoordinateRegion(
            center: cityCenter,
            span: MKCoordinateSpan(latitudeDelta: 0.28, longitudeDelta: 0.28)
        )

        let normalizedCity = normalizeCityName(cityName)
        let primaryQuery = (!normalizedCity.isEmpty && !trimmed.localizedCaseInsensitiveContains(normalizedCity))
            ? "\(normalizedCity) \(trimmed)"
            : trimmed

        async let primaryHits = fetchKeywordBatch(in: cityRegion, query: primaryQuery)
        async let localHits = fetchKeywordBatch(in: cityRegion, query: trimmed)

        let combined = deduplicateDiscovered(await primaryHits + localHits)
        return filterToCity(
            combined,
            cityName: cityName,
            cityCenter: cityCenter,
            maxDistanceMeters: maxDistanceMeters
        )
    }

    /// Pure filter retaining only cafes belonging to `cityName` (or within city metro radius when locality is blank), sorted nearest first.
    static func filterToCity(
        _ items: [DiscoveredCafe],
        cityName: String,
        cityCenter: CLLocationCoordinate2D,
        maxDistanceMeters: Double = 45_000
    ) -> [DiscoveredCafe] {
        let normalizedTarget = normalizeCityName(cityName)
        let centerLoc = CLLocation(latitude: cityCenter.latitude, longitude: cityCenter.longitude)

        let filtered = items.filter { item in
            let itemLoc = CLLocation(latitude: item.latitude, longitude: item.longitude)
            let dist = centerLoc.distance(from: itemLoc)

            if !normalizedTarget.isEmpty {
                let itemCity = normalizeCityName(item.city)
                if !itemCity.isEmpty {
                    // Explicit city metadata must match current city
                    return itemCity.localizedCaseInsensitiveContains(normalizedTarget) ||
                           normalizedTarget.localizedCaseInsensitiveContains(itemCity)
                }
                if item.address.localizedCaseInsensitiveContains(normalizedTarget) {
                    return dist <= maxDistanceMeters * 1.5
                }
            }

            // Fallback when locality metadata is missing: enforce metro radius around city center
            return dist <= maxDistanceMeters
        }

        return filtered.sorted { lhs, rhs in
            let dL = centerLoc.distance(from: CLLocation(latitude: lhs.latitude, longitude: lhs.longitude))
            let dR = centerLoc.distance(from: CLLocation(latitude: rhs.latitude, longitude: rhs.longitude))
            return dL < dR
        }
    }

    static func normalizeCityName(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["市", "特别行政区", "自治州", "地区"] where cleaned.hasSuffix(suffix) && cleaned.count > suffix.count {
            cleaned = String(cleaned.dropLast(suffix.count))
        }
        return cleaned
    }

    static func deduplicateDiscovered(_ items: [DiscoveredCafe]) -> [DiscoveredCafe] {
        var unique: [DiscoveredCafe] = []
        var seenIdentifiers = Set<String>()

        for item in items {
            if let mapID = item.mapItemIdentifier, !mapID.isEmpty {
                if seenIdentifiers.contains(mapID) { continue }
                seenIdentifiers.insert(mapID)
            }

            let normName = MapAnnotationMerger.normalizeName(item.name)
            let isNearDup = unique.contains { existing in
                let dist = CLLocation(latitude: existing.latitude, longitude: existing.longitude)
                    .distance(from: CLLocation(latitude: item.latitude, longitude: item.longitude))
                guard dist < 30 else { return false }
                let existingNorm = MapAnnotationMerger.normalizeName(existing.name)
                return existingNorm == normName || MapAnnotationMerger.nameSimilarity(existingNorm, normName) >= 0.8
            }
            if !isNearDup {
                unique.append(item)
            }
        }
        return unique
    }

    private static func fetchSinglePOIBatch(in region: MKCoordinateRegion) async -> [DiscoveredCafe] {
        do {
            let request = MKLocalPointsOfInterestRequest(coordinateRegion: region)
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
            let response = try await MKLocalSearch(request: request).start()
            return mapItemsToDiscovered(response.mapItems)
        } catch {
            return []
        }
    }

    private static func fetchKeywordBatch(in region: MKCoordinateRegion, query: String) async -> [DiscoveredCafe] {
        do {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.region = region
            request.resultTypes = .pointOfInterest
            let response = try await MKLocalSearch(request: request).start()
            return mapItemsToDiscovered(response.mapItems)
        } catch {
            return []
        }
    }

    private static func mapItemsToDiscovered(_ items: [MKMapItem]) -> [DiscoveredCafe] {
        items.compactMap { item in
            guard let name = item.name, !name.isEmpty else { return nil }
            let placemark = item.placemark
            let coord = placemark.coordinate
            let addressComponents = [
                placemark.administrativeArea,
                placemark.locality,
                placemark.subLocality,
                placemark.thoroughfare,
                placemark.subThoroughfare
            ].compactMap { $0 }.filter { !$0.isEmpty }

            var uniqueAddress: [String] = []
            for part in addressComponents where !uniqueAddress.contains(part) {
                uniqueAddress.append(part)
            }

            return DiscoveredCafe(
                mapItemIdentifier: item.identifier?.rawValue,
                name: name,
                address: uniqueAddress.joined(separator: " "),
                city: placemark.locality ?? placemark.administrativeArea ?? "",
                district: placemark.subLocality ?? "",
                countryCode: placemark.isoCountryCode ?? "CN",
                latitude: coord.latitude,
                longitude: coord.longitude,
                phoneNumber: item.phoneNumber,
                websiteURL: item.url?.absoluteString
            )
        }
    }
}
