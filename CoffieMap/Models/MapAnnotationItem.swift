import CoreLocation
import Foundation

/// Live MapKit search POI before the user saves it to SwiftData.
struct DiscoveredCafe: Identifiable, Hashable, Sendable {
    let id: UUID
    let mapItemIdentifier: String?
    let name: String
    let address: String
    let city: String
    let district: String
    let countryCode: String
    let latitude: Double
    let longitude: Double
    let phoneNumber: String?
    let websiteURL: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    init(
        id: UUID = UUID(),
        mapItemIdentifier: String? = nil,
        name: String,
        address: String = "",
        city: String = "",
        district: String = "",
        countryCode: String = "CN",
        latitude: Double,
        longitude: Double,
        phoneNumber: String? = nil,
        websiteURL: String? = nil
    ) {
        self.id = id
        self.mapItemIdentifier = mapItemIdentifier
        self.name = name
        self.address = address
        self.city = city
        self.district = district
        self.countryCode = countryCode
        self.latitude = latitude
        self.longitude = longitude
        self.phoneNumber = phoneNumber
        self.websiteURL = websiteURL
    }
}

/// Unified render item for the Explore Map (either a saved/seed CafeSpot or live MapKit DiscoveredCafe).
struct MapCafeNode: Identifiable, Hashable {
    let id: UUID
    let spotID: UUID?
    let discoveredCafe: DiscoveredCafe?
    let mapItemIdentifier: String?
    let name: String
    let address: String
    let city: String
    let district: String
    let latitude: Double
    let longitude: Double
    let userStatus: CafeUserStatus
    let businessStatus: CafeBusinessStatus
    let isFavorite: Bool
    let isSeedData: Bool
    let isOpenNow: Bool
    let averageRating: Double?
    let visitCount: Int
    let estimatedAvgPrice: Double
    let currencyCode: String
    let tagKeys: Set<String>
    let tagNames: [String]
    let thumbnailData: Data?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var hasPhotoPin: Bool {
        userStatus == .visited && thumbnailData != nil
    }

    static func from(spot: CafeSpot) -> MapCafeNode {
        MapCafeNode(
            id: spot.id,
            spotID: spot.id,
            discoveredCafe: nil,
            mapItemIdentifier: spot.mapItemIdentifier,
            name: spot.name,
            address: spot.localizedAddress,
            city: spot.city,
            district: spot.district,
            latitude: spot.latitude,
            longitude: spot.longitude,
            userStatus: spot.userStatus,
            businessStatus: spot.businessStatus,
            isFavorite: spot.isFavorite,
            isSeedData: spot.isSeedData,
            isOpenNow: spot.isOpenNow,
            averageRating: spot.averageRating,
            visitCount: spot.visitCount,
            estimatedAvgPrice: spot.estimatedAvgPrice,
            currencyCode: spot.currencyCode,
            tagKeys: spot.tagKeys,
            tagNames: spot.sortedTags.map(\.displayName),
            thumbnailData: spot.latestCoverThumbnailData
        )
    }

    static func from(discovered: DiscoveredCafe) -> MapCafeNode {
        MapCafeNode(
            id: discovered.id,
            spotID: nil,
            discoveredCafe: discovered,
            mapItemIdentifier: discovered.mapItemIdentifier,
            name: discovered.name,
            address: discovered.address,
            city: discovered.city,
            district: discovered.district,
            latitude: discovered.latitude,
            longitude: discovered.longitude,
            userStatus: .none,
            businessStatus: .active,
            isFavorite: false,
            isSeedData: false,
            isOpenNow: true,
            averageRating: nil,
            visitCount: 0,
            estimatedAvgPrice: 35,
            currencyCode: discovered.countryCode == "JP" ? "JPY" : "CNY",
            tagKeys: [],
            tagNames: [],
            thumbnailData: nil
        )
    }
}

/// Clustered annotation for zoomed-out Xiaohongshu photo-stack bubbles.
struct MapDisplayAnnotation: Identifiable, Hashable {
    enum Content: Hashable {
        case single(MapCafeNode)
        case cluster(ClusterPayload)
    }

    struct ClusterPayload: Hashable {
        let label: String
        let count: Int
        let visitedCount: Int
        let wishlistCount: Int
        let previewThumbnails: [Data]
        let memberIDs: [UUID]
        let latitude: Double
        let longitude: Double
        let spanLat: Double
        let spanLon: Double
    }

    let id: String
    let coordinateLat: Double
    let coordinateLon: Double
    let content: Content

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: coordinateLat, longitude: coordinateLon)
    }
}

/// Multi-facet filter criteria with per-category AND/OR rules from PRD.
struct MapFilterCriteria: Equatable, Sendable {
    var searchText: String = ""
    var layerMode: MapLayerMode = .allVisible
    var showSeedPack: Bool = true
    var openNowOnly: Bool = false
    var visitedOnly: Bool = false
    var wishlistOnly: Bool = false
    var favoritesOnly: Bool = false
    var selectedTagKeys: Set<String> = []

    var activeFilterCount: Int {
        var count = selectedTagKeys.count
        if openNowOnly { count += 1 }
        if visitedOnly { count += 1 }
        if wishlistOnly { count += 1 }
        if favoritesOnly { count += 1 }
        return count
    }

    mutating func reset() {
        openNowOnly = false
        visitedOnly = false
        wishlistOnly = false
        favoritesOnly = false
        selectedTagKeys.removeAll()
    }

    func matches(_ node: MapCafeNode) -> Bool {
        // Hide permanently closed places in regular discovery unless personalOnly
        if node.businessStatus == .permanentlyClosed && layerMode != .personalOnly {
            return false
        }

        // Layer mode check
        switch layerMode {
        case .allVisible:
            if node.isSeedData && node.userStatus == .none && !showSeedPack {
                return false
            }
        case .personalOnly:
            if node.userStatus == .none && !node.isFavorite {
                return false
            }
        case .wishlistOnly:
            if node.userStatus != .wishlist {
                return false
            }
        }

        // Global quick status overlays
        if openNowOnly && !node.isOpenNow { return false }
        if visitedOnly && node.userStatus != .visited { return false }
        if wishlistOnly && node.userStatus != .wishlist { return false }
        if favoritesOnly && !node.isFavorite { return false }

        // Search keyword
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            let haystack = "\(node.name) \(node.city) \(node.district) \(node.address) \(node.tagNames.joined(separator: " "))"
            if !haystack.localizedCaseInsensitiveContains(query) {
                return false
            }
        }

        // Tag filtering: grouped by category
        if !selectedTagKeys.isEmpty {
            var byCategory: [CafeTagCategory: [String]] = [:]
            for key in selectedTagKeys {
                let category = BuiltInTagCatalog.definition(for: key)?.category ?? .custom
                byCategory[category, default: []].append(key)
            }

            for (category, keys) in byCategory {
                if category.usesAndWithinCategory {
                    // Must match ALL selected tags in workspace / friendly / custom
                    for key in keys where !node.tagKeys.contains(key) {
                        return false
                    }
                } else {
                    // Must match ANY selected tag in brew / roast / vibe
                    if !keys.contains(where: { node.tagKeys.contains($0) }) {
                        return false
                    }
                }
            }
        }

        return true
    }
}
