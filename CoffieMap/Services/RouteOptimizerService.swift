import CoreLocation
import Foundation
import MapKit

struct RoutePoint: Identifiable, Sendable {
    let id: UUID
    let name: String
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct ComputedWalkingPath: Sendable {
    let polylines: [[CLLocationCoordinate2D]]
    let totalDistanceMeters: Double
    let totalWalkingSeconds: Double
}

/// Optimal Citywalk ordering (exact shortest-path for <=6 stops) and MKDirections walking path loader.
enum RouteOptimizerService {
    /// Finds the optimal visit order minimizing total walking distance (keeps first stop fixed if `fixStart` is true).
    static func optimizeOrder(_ points: [RoutePoint], fixStart: Bool = true) -> [RoutePoint] {
        guard points.count > 2 else { return points }

        if points.count <= 7 {
            let startCandidates = fixStart ? [0] : Array(0..<points.count)
            var bestOrder = points
            var bestDistance = Double.greatestFiniteMagnitude

            for startIdx in startCandidates {
                let start = points[startIdx]
                var rest = points
                rest.remove(at: startIdx)
                for perm in permutations(of: rest) {
                    let candidate = [start] + perm
                    let dist = totalStraightLineDistance(candidate)
                    if dist < bestDistance {
                        bestDistance = dist
                        bestOrder = candidate
                    }
                }
            }
            return bestOrder
        }

        // Greedy nearest-neighbor fallback for larger sets
        var remaining = points
        var ordered: [RoutePoint] = [remaining.removeFirst()]
        while !remaining.isEmpty {
            let last = ordered.last!
            let nextIdx = remaining.indices.min { a, b in
                distance(last, remaining[a]) < distance(last, remaining[b])
            }!
            ordered.append(remaining.remove(at: nextIdx))
        }
        return ordered
    }

    static func totalStraightLineDistance(_ points: [RoutePoint]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total = 0.0
        for i in 0..<(points.count - 1) {
            total += distance(points[i], points[i + 1])
        }
        return total
    }

    static func distance(_ a: RoutePoint, _ b: RoutePoint) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    private static func permutations<T>(of array: [T]) -> [[T]] {
        if array.count <= 1 { return [array] }
        var result: [[T]] = []
        for i in array.indices {
            var remaining = array
            let elem = remaining.remove(at: i)
            for perm in permutations(of: remaining) {
                result.append([elem] + perm)
            }
        }
        return result
    }

    /// Computes real street walking polylines via Apple MapKit MKDirections, gracefully falling back to straight lines offline.
    static func computeWalkingPath(for stops: [RoutePoint]) async -> ComputedWalkingPath {
        guard stops.count >= 2 else {
            return ComputedWalkingPath(polylines: [], totalDistanceMeters: 0, totalWalkingSeconds: 0)
        }

        var polylines: [[CLLocationCoordinate2D]] = []
        var totalMeters = 0.0
        var totalSeconds = 0.0

        for i in 0..<(stops.count - 1) {
            let from = stops[i]
            let to = stops[i + 1]

            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: from.coordinate))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to.coordinate))
            request.transportType = .walking

            if let response = try? await MKDirections(request: request).calculate(),
               let route = response.routes.first {
                let coords = extractCoordinates(from: route.polyline)
                polylines.append(coords)
                totalMeters += route.distance
                totalSeconds += route.expectedTravelTime
            } else {
                // Offline fallback
                let straight = distance(from, to) * 1.25
                polylines.append([from.coordinate, to.coordinate])
                totalMeters += straight
                totalSeconds += straight / 1.25
            }
        }

        return ComputedWalkingPath(
            polylines: polylines,
            totalDistanceMeters: totalMeters,
            totalWalkingSeconds: totalSeconds
        )
    }

    private static func extractCoordinates(from polyline: MKPolyline) -> [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: polyline.pointCount)
        polyline.getCoordinates(&coords, range: NSRange(location: 0, length: polyline.pointCount))
        return coords
    }
}
