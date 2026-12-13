import CoreLocation
import Foundation
import MapKit

/// Pure domain service for dual-layer POI deduplication and zoom-driven spatial clustering.
enum MapAnnotationMerger {
    /// Below this latitudeDelta (~4.2km), individual cafe pins are ALWAYS shown (never locked into clusters).
    static let clusterZoomThreshold: Double = 0.038

    /// Merges local/seed CafeSpot nodes with live MapKit discovered cafes, deduplicating overlaps.
    static func merge(
        savedNodes: [MapCafeNode],
        discovered: [DiscoveredCafe],
        criteria: MapFilterCriteria
    ) -> [MapCafeNode] {
        var result: [MapCafeNode] = savedNodes

        // Only merge discovered live POIs when in .allVisible mode
        if criteria.layerMode == .allVisible {
            for candidate in discovered {
                let isDup = savedNodes.contains { existing in
                    isDuplicate(existing: existing, candidate: candidate)
                }
                if !isDup {
                    result.append(MapCafeNode.from(discovered: candidate))
                }
            }
        }

        // Apply multi-facet filters
        let filtered = result.filter { criteria.matches($0) }

        // Sort priority: visited with photo > favorite > visited > wishlist > discovered
        return filtered.sorted { lhs, rhs in
            priorityScore(lhs) > priorityScore(rhs)
        }
    }

    static func isDuplicate(existing: MapCafeNode, candidate: DiscoveredCafe) -> Bool {
        // Rule 1: Exact MKMapItem.Identifier match
        if let idA = existing.mapItemIdentifier,
           let idB = candidate.mapItemIdentifier,
           !idA.isEmpty, idA == idB {
            return true
        }

        // Rule 2: Distance < 45m AND normalized name similarity >= 0.75 (or containment)
        let locA = CLLocation(latitude: existing.latitude, longitude: existing.longitude)
        let locB = CLLocation(latitude: candidate.latitude, longitude: candidate.longitude)
        let distance = locA.distance(from: locB)
        guard distance < 45.0 else { return false }

        let normA = normalizeName(existing.name)
        let normB = normalizeName(candidate.name)
        if normA.isEmpty || normB.isEmpty { return false }
        if normA == normB || normA.contains(normB) || normB.contains(normA) {
            return true
        }
        return nameSimilarity(normA, normB) >= 0.75
    }

    static func normalizeName(_ name: String) -> String {
        var cleaned = name.lowercased()
        cleaned = cleaned.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "（[^）]*）", with: "", options: .regularExpression)
        let allowed = cleaned.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
        return String(String.UnicodeScalarView(allowed))
    }

    static func nameSimilarity(_ a: String, _ b: String) -> Double {
        let charsA = Array(a)
        let charsB = Array(b)
        let maxLen = max(charsA.count, charsB.count)
        guard maxLen > 0 else { return 1.0 }
        let dist = levenshteinDistance(charsA, charsB)
        return 1.0 - (Double(dist) / Double(maxLen))
    }

    private static func levenshteinDistance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        var curr = Array(repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            curr[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return prev[b.count]
    }

    /// Filters nodes to the currently visible viewport (with gentle margin so panning feels seamless).
    static func visibleNodes(
        from nodes: [MapCafeNode],
        in visibleRegion: MKCoordinateRegion?,
        alwaysInclude selectedID: UUID? = nil,
        paddingFactor: Double = 1.35
    ) -> [MapCafeNode] {
        guard let region = visibleRegion else { return nodes }
        let halfLat = (region.span.latitudeDelta * paddingFactor) / 2.0
        let halfLon = (region.span.longitudeDelta * paddingFactor) / 2.0
        let minLat = region.center.latitude - halfLat
        let maxLat = region.center.latitude + halfLat
        let minLon = region.center.longitude - halfLon
        let maxLon = region.center.longitude + halfLon

        return nodes.filter { node in
            if node.id == selectedID { return true }
            return node.latitude >= minLat && node.latitude <= maxLat &&
                   node.longitude >= minLon && node.longitude <= maxLon
        }
    }

    /// Zoom-driven spatial clustering:
    /// - Street / neighborhood zoom (latitudeDelta <= 0.038): ALWAYS displays individual cafe pins.
    /// - District / city zoom (latitudeDelta > 0.038): clusters into photo-stack bubbles; tapping a cluster zooms cleanly below threshold.
    static func cluster(
        nodes: [MapCafeNode],
        visibleRegion: MKCoordinateRegion? = nil,
        regionSpan: MKCoordinateSpan,
        selectedID: UUID?
    ) -> [MapDisplayAnnotation] {
        let scopedNodes = visibleNodes(from: nodes, in: visibleRegion, alwaysInclude: selectedID)

        // Street / neighborhood view: show concrete individual cafe pins (never permanently locked into clusters!)
        if regionSpan.latitudeDelta <= clusterZoomThreshold {
            // Keep top 120 prioritized pins in viewport to guarantee buttery 120fps rendering
            let displaySet = scopedNodes.count > 120
                ? Array(scopedNodes.prefix(120))
                : scopedNodes
            return displaySet.map {
                MapDisplayAnnotation(
                    id: $0.id.uuidString,
                    coordinateLat: $0.latitude,
                    coordinateLon: $0.longitude,
                    content: .single($0)
                )
            }
        }

        let cellLat = max(regionSpan.latitudeDelta / 5.2, 0.012)
        let cellLon = max(regionSpan.longitudeDelta / 5.2, 0.012)

        struct GridKey: Hashable {
            let x: Int
            let y: Int
        }

        var buckets: [GridKey: [MapCafeNode]] = [:]
        var output: [MapDisplayAnnotation] = []

        for node in scopedNodes {
            if node.id == selectedID {
                output.append(MapDisplayAnnotation(
                    id: node.id.uuidString,
                    coordinateLat: node.latitude,
                    coordinateLon: node.longitude,
                    content: .single(node)
                ))
                continue
            }
            let key = GridKey(
                x: Int(floor(node.longitude / cellLon)),
                y: Int(floor(node.latitude / cellLat))
            )
            buckets[key, default: []].append(node)
        }

        for (key, group) in buckets {
            if group.count == 1, let single = group.first {
                output.append(MapDisplayAnnotation(
                    id: single.id.uuidString,
                    coordinateLat: single.latitude,
                    coordinateLon: single.longitude,
                    content: .single(single)
                ))
            } else {
                let avgLat = group.reduce(0.0) { $0 + $1.latitude } / Double(group.count)
                let avgLon = group.reduce(0.0) { $0 + $1.longitude } / Double(group.count)
                let minLat = group.map(\.latitude).min() ?? avgLat
                let maxLat = group.map(\.latitude).max() ?? avgLat
                let minLon = group.map(\.longitude).min() ?? avgLon
                let maxLon = group.map(\.longitude).max() ?? avgLon

                let sorted = group.sorted { priorityScore($0) > priorityScore($1) }
                let thumbs = Array(sorted.compactMap(\.thumbnailData).prefix(2))
                let visited = group.filter { $0.userStatus == .visited }.count
                let wishlist = group.filter { $0.userStatus == .wishlist }.count

                let regionLabel: String = {
                    if regionSpan.latitudeDelta > 0.5 {
                        return mostCommonNonEmpty(group.map(\.city)) ?? "探索区域"
                    } else {
                        return mostCommonNonEmpty(group.map(\.district))
                            ?? mostCommonNonEmpty(group.map(\.city))
                            ?? "附近"
                    }
                }()

                // Ensure tapping a cluster always zooms in meaningfully (directly below threshold when tight!)
                let rawSpanLat = max((maxLat - minLat) * 1.45, 0.014)
                let rawSpanLon = max((maxLon - minLon) * 1.45, 0.014)
                let targetSpanLat = min(rawSpanLat, max(0.022, regionSpan.latitudeDelta * 0.42))
                let targetSpanLon = min(rawSpanLon, max(0.022, regionSpan.longitudeDelta * 0.42))

                let payload = MapDisplayAnnotation.ClusterPayload(
                    label: regionLabel,
                    count: group.count,
                    visitedCount: visited,
                    wishlistCount: wishlist,
                    previewThumbnails: thumbs,
                    memberIDs: group.map(\.id),
                    latitude: avgLat,
                    longitude: avgLon,
                    spanLat: targetSpanLat,
                    spanLon: targetSpanLon
                )
                output.append(MapDisplayAnnotation(
                    id: "cluster-\(key.x)-\(key.y)-\(group.count)",
                    coordinateLat: avgLat,
                    coordinateLon: avgLon,
                    content: .cluster(payload)
                ))
            }
        }

        return output
    }

    private static func priorityScore(_ node: MapCafeNode) -> Int {
        var score = 0
        if node.hasPhotoPin { score += 50 }
        if node.isFavorite { score += 30 }
        switch node.userStatus {
        case .visited: score += 20
        case .wishlist: score += 10
        case .none: score += node.isSeedData ? 4 : 1
        }
        return score
    }

    private static func mostCommonNonEmpty(_ values: [String]) -> String? {
        var counts: [String: Int] = [:]
        for v in values where !v.isEmpty {
            counts[v, default: 0] += 1
        }
        return counts.max(by: { $0.value < $1.value })?.key
    }
}
