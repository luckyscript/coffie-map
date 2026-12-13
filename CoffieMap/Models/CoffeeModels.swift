import CoreLocation
import Foundation
import SwiftData

// MARK: - CafeSpot (CloudKit-compatible SwiftData @Model)
@Model
final class CafeSpot {
    var id: UUID = UUID()
    var mapItemIdentifier: String?
    var name: String = ""
    var localizedAddress: String = ""
    var city: String = ""
    var district: String = ""
    var countryCode: String = "CN"
    var latitude: Double = 0.0
    var longitude: Double = 0.0
    var coordinateSourceRaw: String = CoordinateSource.appleMapKit.rawValue
    var userStatusRaw: String = CafeUserStatus.none.rawValue
    var businessStatusRaw: String = CafeBusinessStatus.active.rawValue
    var isFavorite: Bool = false
    var isSeedData: Bool = false
    var seedPackId: String?
    var personalNote: String = ""
    var estimatedAvgPrice: Double = 38.0
    var currencyCode: String = "CNY"
    /// Format: "09:00-19:00"
    var openingHoursText: String = "09:00-19:00"
    var phoneNumber: String?
    var websiteURL: String?
    var remoteCommunityPlaceId: String?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \CheckInRecord.spot)
    var checkIns: [CheckInRecord]? = []

    @Relationship(inverse: \CafeTag.spots)
    var tags: [CafeTag]? = []

    @Relationship(deleteRule: .cascade, inverse: \CafeListItem.spot)
    var listItems: [CafeListItem]? = []

    @Relationship(deleteRule: .nullify, inverse: \CitywalkStop.spot)
    var citywalkStops: [CitywalkStop]? = []

    init(
        id: UUID = UUID(),
        mapItemIdentifier: String? = nil,
        name: String,
        localizedAddress: String = "",
        city: String = "",
        district: String = "",
        countryCode: String = "CN",
        latitude: Double,
        longitude: Double,
        coordinateSource: CoordinateSource = .appleMapKit,
        userStatus: CafeUserStatus = .none,
        businessStatus: CafeBusinessStatus = .active,
        isFavorite: Bool = false,
        isSeedData: Bool = false,
        seedPackId: String? = nil,
        personalNote: String = "",
        estimatedAvgPrice: Double = 38.0,
        currencyCode: String = "CNY",
        openingHoursText: String = "09:00-19:00"
    ) {
        self.id = id
        self.mapItemIdentifier = mapItemIdentifier
        self.name = name
        self.localizedAddress = localizedAddress
        self.city = city
        self.district = district
        self.countryCode = countryCode
        self.latitude = latitude
        self.longitude = longitude
        self.coordinateSourceRaw = coordinateSource.rawValue
        self.userStatusRaw = userStatus.rawValue
        self.businessStatusRaw = businessStatus.rawValue
        self.isFavorite = isFavorite
        self.isSeedData = isSeedData
        self.seedPackId = seedPackId
        self.personalNote = personalNote
        self.estimatedAvgPrice = estimatedAvgPrice
        self.currencyCode = currencyCode
        self.openingHoursText = openingHoursText
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    // MARK: - Computed Helpers
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var coordinateSource: CoordinateSource {
        get { CoordinateSource(rawValue: coordinateSourceRaw) ?? .appleMapKit }
        set { coordinateSourceRaw = newValue.rawValue }
    }

    var userStatus: CafeUserStatus {
        get { CafeUserStatus(rawValue: userStatusRaw) ?? .none }
        set { userStatusRaw = newValue.rawValue }
    }

    var businessStatus: CafeBusinessStatus {
        get { CafeBusinessStatus(rawValue: businessStatusRaw) ?? .active }
        set { businessStatusRaw = newValue.rawValue }
    }

    var sortedCheckIns: [CheckInRecord] {
        (checkIns ?? []).sorted { $0.visitedAt > $1.visitedAt }
    }

    var visitCount: Int {
        checkIns?.count ?? 0
    }

    var averageRating: Double? {
        let records = checkIns ?? []
        guard !records.isEmpty else { return nil }
        let sum = records.reduce(0.0) { $0 + $1.overallRating }
        return (sum / Double(records.count) * 10).rounded() / 10
    }

    var latestCoverThumbnailData: Data? {
        for record in sortedCheckIns {
            if let thumb = record.coverPhoto?.thumbnailData ?? record.coverPhoto?.imageData {
                return thumb
            }
        }
        return nil
    }

    var tagKeys: Set<String> {
        Set((tags ?? []).map(\.key))
    }

    var sortedTags: [CafeTag] {
        (tags ?? []).sorted { $0.displayName < $1.displayName }
    }

    /// Evaluates whether the shop is likely open right now based on "HH:mm-HH:mm" openingHoursText.
    var isOpenNow: Bool {
        guard businessStatus == .active else { return false }
        let parts = openingHoursText.split(separator: "-")
        guard parts.count == 2 else { return true }
        let calendar = Calendar.current
        let now = Date()
        let currentMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        func parseMinutes(_ str: Substring) -> Int? {
            let comps = str.trimmingCharacters(in: .whitespaces).split(separator: ":")
            guard comps.count == 2, let h = Int(comps[0]), let m = Int(comps[1]) else { return nil }
            return h * 60 + m
        }

        guard let start = parseMinutes(parts[0]), let end = parseMinutes(parts[1]) else { return true }
        if end >= start {
            return currentMinutes >= start && currentMinutes <= end
        } else {
            // Overnight hours (e.g., 10:00-02:00)
            return currentMinutes >= start || currentMinutes <= end
        }
    }

    var regionSummary: String {
        if !city.isEmpty && !district.isEmpty {
            return "\(city) · \(district)"
        }
        return city.isEmpty ? localizedAddress : city
    }
}

// MARK: - CafeTag
@Model
final class CafeTag {
    var id: UUID = UUID()
    var key: String = ""
    var displayName: String = ""
    var categoryRaw: String = CafeTagCategory.custom.rawValue
    var sfSymbol: String = "tag.fill"
    var isBuiltIn: Bool = false

    var spots: [CafeSpot]? = []

    init(
        id: UUID = UUID(),
        key: String,
        displayName: String,
        category: CafeTagCategory,
        sfSymbol: String = "tag.fill",
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.key = key
        self.displayName = displayName
        self.categoryRaw = category.rawValue
        self.sfSymbol = sfSymbol
        self.isBuiltIn = isBuiltIn
    }

    var category: CafeTagCategory {
        get { CafeTagCategory(rawValue: categoryRaw) ?? .custom }
        set { categoryRaw = newValue.rawValue }
    }
}

// MARK: - CheckInRecord
@Model
final class CheckInRecord {
    var id: UUID = UUID()
    var spot: CafeSpot?
    var visitedAt: Date = Date()
    var overallRating: Double = 4.5
    var flavorRating: Double?
    var ambianceRating: Double?
    var workFriendlyRating: Double?
    var serviceRating: Double?
    var notes: String = ""
    var totalCost: Double = 0.0
    var currencyCode: String = "CNY"
    var visibility: String = "private"
    var focusDurationSeconds: Int?
    var linkedCitywalkStopId: UUID?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \DrinkEntry.checkIn)
    var drinks: [DrinkEntry]? = []

    @Relationship(deleteRule: .cascade, inverse: \CheckInPhoto.checkIn)
    var photos: [CheckInPhoto]? = []

    init(
        id: UUID = UUID(),
        spot: CafeSpot? = nil,
        visitedAt: Date = Date(),
        overallRating: Double = 4.5,
        flavorRating: Double? = nil,
        ambianceRating: Double? = nil,
        workFriendlyRating: Double? = nil,
        serviceRating: Double? = nil,
        notes: String = "",
        totalCost: Double = 0.0,
        currencyCode: String = "CNY",
        focusDurationSeconds: Int? = nil,
        linkedCitywalkStopId: UUID? = nil
    ) {
        self.id = id
        self.spot = spot
        self.visitedAt = visitedAt
        self.overallRating = overallRating
        self.flavorRating = flavorRating
        self.ambianceRating = ambianceRating
        self.workFriendlyRating = workFriendlyRating
        self.serviceRating = serviceRating
        self.notes = notes
        self.totalCost = totalCost
        self.currencyCode = currencyCode
        self.focusDurationSeconds = focusDurationSeconds
        self.linkedCitywalkStopId = linkedCitywalkStopId
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var sortedDrinks: [DrinkEntry] {
        (drinks ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var primaryDrink: DrinkEntry? {
        sortedDrinks.first
    }

    var sortedPhotos: [CheckInPhoto] {
        (photos ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var coverPhoto: CheckInPhoto? {
        sortedPhotos.first(where: \.isCover) ?? sortedPhotos.first
    }

    var allFlavorNotes: [FlavorNote] {
        var seen = Set<String>()
        var result: [FlavorNote] = []
        for drink in sortedDrinks {
            for note in drink.flavorNotes where !seen.contains(note.key) {
                seen.insert(note.key)
                result.append(note)
            }
        }
        return result
    }

    var beanSkin: BeanSkin {
        if let drink = primaryDrink {
            return drink.brewMethod.beanSkin(roastLevel: drink.roastLevel)
        }
        return .darkRoast
    }

    var computedCost: Double {
        let drinkSum = (drinks ?? []).reduce(0.0) { $0 + ($1.price ?? 0.0) }
        return drinkSum > 0 ? drinkSum : totalCost
    }
}

// MARK: - DrinkEntry
@Model
final class DrinkEntry {
    var id: UUID = UUID()
    var checkIn: CheckInRecord?
    var sortOrder: Int = 0
    var name: String = ""
    var brewMethodRaw: String = BrewMethod.pourover.rawValue
    var price: Double?
    var temperatureRaw: String = DrinkTemperature.iced.rawValue
    var beanOrigin: String = ""
    var beanVariety: String = ""
    var processMethod: String = ""
    var roastLevel: Int?
    var flavorTagKeysCSV: String = ""
    var tastingComment: String = ""

    init(
        id: UUID = UUID(),
        checkIn: CheckInRecord? = nil,
        sortOrder: Int = 0,
        name: String,
        brewMethod: BrewMethod = .pourover,
        price: Double? = nil,
        temperature: DrinkTemperature = .iced,
        beanOrigin: String = "",
        beanVariety: String = "",
        processMethod: String = "",
        roastLevel: Int? = nil,
        flavorKeys: [String] = [],
        tastingComment: String = ""
    ) {
        self.id = id
        self.checkIn = checkIn
        self.sortOrder = sortOrder
        self.name = name
        self.brewMethodRaw = brewMethod.rawValue
        self.price = price
        self.temperatureRaw = temperature.rawValue
        self.beanOrigin = beanOrigin
        self.beanVariety = beanVariety
        self.processMethod = processMethod
        self.roastLevel = roastLevel
        self.flavorTagKeysCSV = flavorKeys.joined(separator: ",")
        self.tastingComment = tastingComment
    }

    var brewMethod: BrewMethod {
        get { BrewMethod(rawValue: brewMethodRaw) ?? .other }
        set { brewMethodRaw = newValue.rawValue }
    }

    var temperature: DrinkTemperature {
        get { DrinkTemperature(rawValue: temperatureRaw) ?? .iced }
        set { temperatureRaw = newValue.rawValue }
    }

    var flavorKeys: [String] {
        get {
            flavorTagKeysCSV
                .split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        set {
            flavorTagKeysCSV = newValue.joined(separator: ",")
        }
    }

    var flavorNotes: [FlavorNote] {
        flavorKeys.compactMap { FlavorCatalog.note(for: $0) }
    }
}

// MARK: - CheckInPhoto
@Model
final class CheckInPhoto {
    var id: UUID = UUID()
    var checkIn: CheckInRecord?
    var sortOrder: Int = 0
    var isCover: Bool = false
    @Attribute(.externalStorage) var imageData: Data?
    var thumbnailData: Data?
    var capturedAt: Date?
    var exifLatitude: Double?
    var exifLongitude: Double?

    init(
        id: UUID = UUID(),
        checkIn: CheckInRecord? = nil,
        sortOrder: Int = 0,
        isCover: Bool = false,
        imageData: Data? = nil,
        thumbnailData: Data? = nil,
        capturedAt: Date? = nil,
        exifLatitude: Double? = nil,
        exifLongitude: Double? = nil
    ) {
        self.id = id
        self.checkIn = checkIn
        self.sortOrder = sortOrder
        self.isCover = isCover
        self.imageData = imageData
        self.thumbnailData = thumbnailData
        self.capturedAt = capturedAt
        self.exifLatitude = exifLatitude
        self.exifLongitude = exifLongitude
    }
}

// MARK: - CafeList & CafeListItem
@Model
final class CafeList {
    var id: UUID = UUID()
    var title: String = ""
    var subtitle: String = ""
    var iconName: String = "cup.and.saucer.fill"
    var accentHex: String = "5C3A21"
    var sortOrder: Int = 0
    var isShared: Bool = false
    var shareURLString: String?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \CafeListItem.list)
    var items: [CafeListItem]? = []

    init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "",
        iconName: String = "cup.and.saucer.fill",
        accentHex: String = "5C3A21",
        sortOrder: Int = 0
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.accentHex = accentHex
        self.sortOrder = sortOrder
        self.createdAt = Date()
    }

    var sortedItems: [CafeListItem] {
        (items ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var spots: [CafeSpot] {
        sortedItems.compactMap(\.spot)
    }
}

@Model
final class CafeListItem {
    var id: UUID = UUID()
    var list: CafeList?
    var spot: CafeSpot?
    var sortOrder: Int = 0
    var recommendReason: String = ""
    var addedAt: Date = Date()

    init(
        id: UUID = UUID(),
        list: CafeList? = nil,
        spot: CafeSpot? = nil,
        sortOrder: Int = 0,
        recommendReason: String = ""
    ) {
        self.id = id
        self.list = list
        self.spot = spot
        self.sortOrder = sortOrder
        self.recommendReason = recommendReason
        self.addedAt = Date()
    }
}

// MARK: - CitywalkRoute & CitywalkStop
@Model
final class CitywalkRoute {
    var id: UUID = UUID()
    var title: String = ""
    var statusRaw: String = CitywalkStatus.planning.rawValue
    var estimatedDistanceMeters: Double = 0
    var estimatedWalkingSeconds: Double = 0
    var startedAt: Date?
    var completedAt: Date?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \CitywalkStop.route)
    var stops: [CitywalkStop]? = []

    init(
        id: UUID = UUID(),
        title: String,
        status: CitywalkStatus = .planning,
        estimatedDistanceMeters: Double = 0,
        estimatedWalkingSeconds: Double = 0
    ) {
        self.id = id
        self.title = title
        self.statusRaw = status.rawValue
        self.estimatedDistanceMeters = estimatedDistanceMeters
        self.estimatedWalkingSeconds = estimatedWalkingSeconds
        self.createdAt = Date()
    }

    var status: CitywalkStatus {
        get { CitywalkStatus(rawValue: statusRaw) ?? .planning }
        set { statusRaw = newValue.rawValue }
    }

    var sortedStops: [CitywalkStop] {
        (stops ?? []).sorted { $0.orderIndex < $1.orderIndex }
    }

    var completedCount: Int {
        sortedStops.filter { $0.stopStatus == .checkedIn }.count
    }

    var handledCount: Int {
        sortedStops.filter { $0.stopStatus != .pending }.count
    }

    var nextPendingStop: CitywalkStop? {
        sortedStops.first { $0.stopStatus == .pending }
    }
}

@Model
final class CitywalkStop {
    var id: UUID = UUID()
    var route: CitywalkRoute?
    var spot: CafeSpot?
    var orderIndex: Int = 0
    var stopStatusRaw: String = CitywalkStopStatus.pending.rawValue
    var linkedCheckInId: UUID?

    init(
        id: UUID = UUID(),
        route: CitywalkRoute? = nil,
        spot: CafeSpot? = nil,
        orderIndex: Int = 0,
        stopStatus: CitywalkStopStatus = .pending
    ) {
        self.id = id
        self.route = route
        self.spot = spot
        self.orderIndex = orderIndex
        self.stopStatusRaw = stopStatus.rawValue
    }

    var stopStatus: CitywalkStopStatus {
        get { CitywalkStopStatus(rawValue: stopStatusRaw) ?? .pending }
        set { stopStatusRaw = newValue.rawValue }
    }
}

// MARK: - AchievementState
@Model
final class AchievementState {
    var id: UUID = UUID()
    var badgeKey: String = ""
    var unlockedAt: Date = Date()
    var isNotified: Bool = false

    init(id: UUID = UUID(), badgeKey: String, unlockedAt: Date = Date(), isNotified: Bool = false) {
        self.id = id
        self.badgeKey = badgeKey
        self.unlockedAt = unlockedAt
        self.isNotified = isNotified
    }
}
