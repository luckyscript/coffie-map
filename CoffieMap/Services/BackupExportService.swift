import Foundation

/// Portable JSON codecs for full personal backup & lightweight `.coffielist` friend sharing.
struct PortableBackupPayload: Codable, Sendable {
    struct SpotDTO: Codable, Sendable {
        let id: UUID
        let name: String
        let address: String
        let city: String
        let district: String
        let countryCode: String
        let latitude: Double
        let longitude: Double
        let userStatus: String
        let isFavorite: Bool
        let personalNote: String
        let tagKeys: [String]
    }

    struct CheckInDTO: Codable, Sendable {
        let id: UUID
        let spotName: String
        let visitedAt: Date
        let overallRating: Double
        let notes: String
        let totalCost: Double
        let currencyCode: String
        let drinks: [String]
        let flavorKeys: [String]
    }

    let exportedAt: Date
    let appVersion: String
    let spots: [SpotDTO]
    let checkIns: [CheckInDTO]
}

struct PortableCoffeeListPayload: Codable, Sendable {
    struct Entry: Codable, Sendable {
        let name: String
        let address: String
        let city: String
        let district: String
        let latitude: Double
        let longitude: Double
        let tagKeys: [String]
        let recommendReason: String
    }

    let listTitle: String
    let subtitle: String
    let exportedAt: Date
    let entries: [Entry]
}

enum BackupExportService {
    static func exportBackupJSON(spots: [CafeSpot], checkIns: [CheckInRecord]) throws -> URL {
        let payload = PortableBackupPayload(
            exportedAt: Date(),
            appVersion: "1.0.0",
            spots: spots.map {
                .init(
                    id: $0.id,
                    name: $0.name,
                    address: $0.localizedAddress,
                    city: $0.city,
                    district: $0.district,
                    countryCode: $0.countryCode,
                    latitude: $0.latitude,
                    longitude: $0.longitude,
                    userStatus: $0.userStatusRaw,
                    isFavorite: $0.isFavorite,
                    personalNote: $0.personalNote,
                    tagKeys: Array($0.tagKeys)
                )
            },
            checkIns: checkIns.map {
                .init(
                    id: $0.id,
                    spotName: $0.spot?.name ?? "未知咖啡馆",
                    visitedAt: $0.visitedAt,
                    overallRating: $0.overallRating,
                    notes: $0.notes,
                    totalCost: $0.computedCost,
                    currencyCode: $0.currencyCode,
                    drinks: $0.sortedDrinks.map(\.name),
                    flavorKeys: $0.allFlavorNotes.map(\.key)
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("CoffieMap-Backup.json")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func exportListJSON(_ list: CafeList) throws -> URL {
        let payload = PortableCoffeeListPayload(
            listTitle: list.title,
            subtitle: list.subtitle,
            exportedAt: Date(),
            entries: list.sortedItems.compactMap { item in
                guard let spot = item.spot else { return nil }
                return .init(
                    name: spot.name,
                    address: spot.localizedAddress,
                    city: spot.city,
                    district: spot.district,
                    latitude: spot.latitude,
                    longitude: spot.longitude,
                    tagKeys: Array(spot.tagKeys),
                    recommendReason: item.recommendReason
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)

        let safeName = list.title.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).coffielist.json")
        try data.write(to: url, options: .atomic)
        return url
    }
}
