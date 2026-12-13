import CoreLocation
import MapKit
import SwiftData
import XCTest
@testable import CoffieMap

final class CoffieMapCoreTests: XCTestCase {

    // MARK: - Dual-Layer POI Deduplication
    func testDeduplicationByDistanceAndNormalizedName() {
        let saved = MapCafeNode(
            id: UUID(),
            spotID: UUID(),
            discoveredCafe: nil,
            mapItemIdentifier: nil,
            name: "O.P.S. CAFE（太原路店）",
            address: "上海市徐汇区太原路177弄1号甲",
            city: "上海",
            district: "徐汇区",
            latitude: 31.2063,
            longitude: 121.4562,
            userStatus: .visited,
            businessStatus: .active,
            isFavorite: true,
            isSeedData: true,
            isOpenNow: true,
            averageRating: 5.0,
            visitCount: 2,
            estimatedAvgPrice: 52,
            currencyCode: "CNY",
            tagKeys: ["brew.special", "brew.pourover"],
            tagNames: ["创意特调", "手冲"],
            thumbnailData: nil
        )

        // Nearby MapKit result 15m away without branch suffix -> should deduplicate
        let nearbyDup = DiscoveredCafe(
            name: "OPS Cafe",
            city: "上海",
            district: "徐汇区",
            latitude: 31.20635,
            longitude: 121.45628
        )

        // Distinct cafe 200m away -> should be preserved
        let distinct = DiscoveredCafe(
            name: "Manner Coffee",
            city: "上海",
            district: "徐汇区",
            latitude: 31.2085,
            longitude: 121.4580
        )

        let merged = MapAnnotationMerger.merge(
            savedNodes: [saved],
            discovered: [nearbyDup, distinct],
            criteria: MapFilterCriteria()
        )

        XCTAssertEqual(merged.count, 2)
        XCTAssertTrue(merged.contains(where: { $0.id == saved.id }))
        XCTAssertTrue(merged.contains(where: { $0.name == "Manner Coffee" }))
    }

    // MARK: - Multi-Facet Specialty Filter (OR within Brew, AND within Workspace)
    func testMultiFacetFilterAndOrSemantics() {
        let cafeA = MapCafeNode(
            id: UUID(), spotID: UUID(), discoveredCafe: nil, mapItemIdentifier: nil,
            name: "A馆", address: "", city: "上海", district: "静安",
            latitude: 31.22, longitude: 121.45,
            userStatus: .visited, businessStatus: .active, isFavorite: false,
            isSeedData: true, isOpenNow: true, averageRating: 4.8, visitCount: 1,
            estimatedAvgPrice: 40, currencyCode: "CNY",
            tagKeys: ["brew.pourover", "space.outlets", "space.wifi"],
            tagNames: ["手冲", "插座充足", "高速 WiFi"],
            thumbnailData: nil
        )
        let cafeB = MapCafeNode(
            id: UUID(), spotID: UUID(), discoveredCafe: nil, mapItemIdentifier: nil,
            name: "B馆", address: "", city: "上海", district: "徐汇",
            latitude: 31.21, longitude: 121.45,
            userStatus: .wishlist, businessStatus: .active, isFavorite: false,
            isSeedData: true, isOpenNow: true, averageRating: nil, visitCount: 0,
            estimatedAvgPrice: 45, currencyCode: "CNY",
            tagKeys: ["brew.special", "space.outlets"],
            tagNames: ["创意特调", "插座充足"],
            thumbnailData: nil
        )

        // Brew OR: pourover OR special -> both A and B match
        var criteria = MapFilterCriteria()
        criteria.selectedTagKeys = ["brew.pourover", "brew.special"]
        XCTAssertTrue(criteria.matches(cafeA))
        XCTAssertTrue(criteria.matches(cafeB))

        // Add Workspace AND: outlets AND wifi -> only A matches!
        criteria.selectedTagKeys.insert("space.outlets")
        criteria.selectedTagKeys.insert("space.wifi")
        XCTAssertTrue(criteria.matches(cafeA))
        XCTAssertFalse(criteria.matches(cafeB))
    }

    // MARK: - Citywalk Optimal Route Ordering
    func testCitywalkRouteOptimizerReducesDistance() {
        let p1 = RoutePoint(id: UUID(), name: "Start", latitude: 31.200, longitude: 121.440)
        let pFar = RoutePoint(id: UUID(), name: "Far", latitude: 31.230, longitude: 121.470)
        let pMid = RoutePoint(id: UUID(), name: "Mid", latitude: 31.212, longitude: 121.452)
        let pNear = RoutePoint(id: UUID(), name: "Near", latitude: 31.205, longitude: 121.445)

        let zigzag = [p1, pFar, pNear, pMid]
        let optimized = RouteOptimizerService.optimizeOrder(zigzag, fixStart: true)

        XCTAssertEqual(optimized.first?.id, p1.id)
        XCTAssertLessThan(
            RouteOptimizerService.totalStraightLineDistance(optimized),
            RouteOptimizerService.totalStraightLineDistance(zigzag)
        )
    }

    // MARK: - China Mainland vs Global Coordinate Conversion
    func testCoordinateConverterChinaVsTokyo() {
        let shanghaiWGS = CLLocationCoordinate2D(latitude: 31.2136, longitude: 121.4419)
        let shanghaiAligned = CoordinateConverter.wgs84ToMapKitCompatible(shanghaiWGS)
        XCTAssertNotEqual(shanghaiAligned.latitude, shanghaiWGS.latitude)

        let tokyoWGS = CLLocationCoordinate2D(latitude: 35.6673, longitude: 139.7116)
        let tokyoAligned = CoordinateConverter.wgs84ToMapKitCompatible(tokyoWGS)
        XCTAssertEqual(tokyoAligned.latitude, tokyoWGS.latitude, accuracy: 0.000001)
        XCTAssertEqual(tokyoAligned.longitude, tokyoWGS.longitude, accuracy: 0.000001)
    }

    // MARK: - Physics Bean Jar Skin Mapping
    func testBeanSkinMapping() {
        XCTAssertEqual(BrewMethod.pourover.beanSkin(roastLevel: 2), .lightRoast)
        XCTAssertEqual(BrewMethod.pourover.beanSkin(roastLevel: 5), .darkRoast)
        XCTAssertEqual(BrewMethod.latte.beanSkin(roastLevel: 3), .latteSwirl)
        XCTAssertEqual(BrewMethod.special.beanSkin(roastLevel: nil), .specialCitrus)
    }

    // MARK: - Multi-Device CloudKit Deduplication
    @MainActor
    func testCloudSyncDeduplicationMergesDuplicateTagsAndSeedCafes() throws {
        let schema = Schema([
            CafeSpot.self, CafeTag.self, CheckInRecord.self,
            DrinkEntry.self, CheckInPhoto.self, CafeList.self,
            CafeListItem.self, CitywalkRoute.self, CitywalkStop.self,
            AchievementState.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let ctx = container.mainContext

        // Simulate two devices each seeding the same built-in tag & seed cafe before CloudKit merged
        let tag1 = CafeTag(key: "brew.pourover", displayName: "手冲", category: .brew, isBuiltIn: true)
        let tag2 = CafeTag(key: "brew.pourover", displayName: "手冲", category: .brew, isBuiltIn: true)
        ctx.insert(tag1)
        ctx.insert(tag2)

        let spotA = CafeSpot(
            name: "O.P.S. CAFE", city: "上海", latitude: 31.2063, longitude: 121.4562,
            userStatus: .visited, isSeedData: true, seedPackId: "starter-cities-v1"
        )
        spotA.tags = [tag1]
        let spotB = CafeSpot(
            name: "O.P.S. CAFE", city: "上海", latitude: 31.2063, longitude: 121.4562,
            userStatus: .none, isSeedData: true, seedPackId: "starter-cities-v1"
        )
        spotB.tags = [tag2]
        ctx.insert(spotA)
        ctx.insert(spotB)

        let visit = CheckInRecord(spot: spotB, overallRating: 5.0, notes: "第二台设备上的打卡")
        ctx.insert(visit)
        try ctx.save()

        SeedDataService.deduplicateCloudSyncArtifacts(context: ctx)

        let remainingTags = try ctx.fetch(FetchDescriptor<CafeTag>())
        let remainingSpots = try ctx.fetch(FetchDescriptor<CafeSpot>())
        let remainingVisits = try ctx.fetch(FetchDescriptor<CheckInRecord>())

        XCTAssertEqual(remainingTags.count, 1)
        XCTAssertEqual(remainingSpots.count, 1)
        XCTAssertEqual(remainingVisits.count, 1)
        XCTAssertEqual(remainingVisits.first?.spot?.id, remainingSpots.first?.id)
    }

    // MARK: - 2x2 Tiled Discovery Deduplication
    func testTiledSearchDeduplicatesOverlappingQuadrantResults() {
        let a = DiscoveredCafe(mapItemIdentifier: "ID-100", name: "蓝瓶咖啡", latitude: 31.22, longitude: 121.45)
        let aDupID = DiscoveredCafe(mapItemIdentifier: "ID-100", name: "蓝瓶咖啡（分店）", latitude: 31.22005, longitude: 121.45005)
        let b = DiscoveredCafe(name: "独立手冲馆", latitude: 31.23, longitude: 121.46)
        let bDupNear = DiscoveredCafe(name: "独立手冲馆", latitude: 31.23008, longitude: 121.46008)
        let c = DiscoveredCafe(name: "街角烘焙所", latitude: 31.24, longitude: 121.47)

        let deduped = MapSearchService.deduplicateDiscovered([a, aDupID, b, bDupNear, c])
        XCTAssertEqual(deduped.count, 3)
    }

    // MARK: - Street-Level Zoom Never Locks Into Clusters
    func testStreetLevelZoomShowsIndividualPinsEvenWithManyCafes() {
        let center = CLLocationCoordinate2D(latitude: 31.215, longitude: 121.455)
        let nodes: [MapCafeNode] = (0..<65).map { idx in
            let offsetLat = Double(idx / 8) * 0.002 - 0.008
            let offsetLon = Double(idx % 8) * 0.002 - 0.008
            return MapCafeNode(
                id: UUID(), spotID: nil, discoveredCafe: nil, mapItemIdentifier: nil,
                name: "咖啡馆 \(idx)", address: "", city: "上海", district: "徐汇区",
                latitude: center.latitude + offsetLat,
                longitude: center.longitude + offsetLon,
                userStatus: .none, businessStatus: .active, isFavorite: false,
                isSeedData: false, isOpenNow: true, averageRating: nil, visitCount: 0,
                estimatedAvgPrice: 35, currencyCode: "CNY", tagKeys: [], tagNames: [], thumbnailData: nil
            )
        }

        // Street-level zoom (0.025 <= 0.038) -> MUST display individual pins, ZERO clusters!
        let streetRegion = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025))
        let streetAnnotations = MapAnnotationMerger.cluster(
            nodes: nodes,
            visibleRegion: streetRegion,
            regionSpan: streetRegion.span,
            selectedID: nil
        )
        XCTAssertEqual(streetAnnotations.count, 65)
        XCTAssertTrue(streetAnnotations.allSatisfy {
            if case .single = $0.content { return true }
            return false
        })

        // City-level zoom (0.14 > 0.038) -> SHOULD cluster into district bubbles
        let cityRegion = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.14, longitudeDelta: 0.14))
        let cityAnnotations = MapAnnotationMerger.cluster(
            nodes: nodes,
            visibleRegion: cityRegion,
            regionSpan: cityRegion.span,
            selectedID: nil
        )
        XCTAssertTrue(cityAnnotations.contains {
            if case .cluster = $0.content { return true }
            return false
        })
    }

    // MARK: - Spatial Tile Cache Prevents Redundant Pan Queries
    func testSpatialTileCacheSkipsAlreadySearchedTiles() {
        var cache = SpatialTileCache(ttlSeconds: 600)
        let regionA = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 31.215, longitude: 121.455),
            span: MKCoordinateSpan(latitudeDelta: 0.024, longitudeDelta: 0.024)
        )

        let firstBatch = cache.uncachedTiles(covering: regionA)
        XCTAssertFalse(firstBatch.isEmpty)
        cache.markSearched(firstBatch)

        // Panning trivially within same region -> 0 uncached tiles!
        let repeatBatch = cache.uncachedTiles(covering: regionA)
        XCTAssertTrue(repeatBatch.isEmpty)

        // Panning ~3km east -> only newly entered tiles are returned
        let regionB = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 31.215, longitude: 121.485),
            span: MKCoordinateSpan(latitudeDelta: 0.024, longitudeDelta: 0.024)
        )
        let eastBatch = cache.uncachedTiles(covering: regionB)
        XCTAssertFalse(eastBatch.isEmpty)
        XCTAssertTrue(Set(eastBatch).isDisjoint(with: Set(firstBatch)))
    }

    // MARK: - City-Scoped Search Filter
    func testCityScopedSearchFilterExcludesOtherCitiesAndSortsByDistance() {
        let shenzhenCenter = CLLocationCoordinate2D(latitude: 22.5431, longitude: 114.0579)
        let szNear = DiscoveredCafe(name: "Manner（福田店）", address: "深圳市福田区", city: "深圳市", latitude: 22.5440, longitude: 114.0590)
        let szFar = DiscoveredCafe(name: "Manner（南山店）", address: "深圳市南山区", city: "深圳市", latitude: 22.5230, longitude: 113.9300)
        let shanghai = DiscoveredCafe(name: "Manner（静安店）", address: "上海市静安区", city: "上海市", latitude: 31.2245, longitude: 121.4508)
        let beijing = DiscoveredCafe(name: "Manner（朝阳店）", address: "北京市朝阳区", city: "北京市", latitude: 39.9219, longitude: 116.4435)

        let results = MapSearchService.filterToCity(
            [shanghai, szFar, beijing, szNear],
            cityName: "深圳市",
            cityCenter: shenzhenCenter
        )

        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results.first?.name, "Manner（福田店）")
        XCTAssertEqual(results.last?.name, "Manner（南山店）")
    }
}
