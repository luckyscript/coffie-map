import Foundation
import SwiftData

/// Maintains built-in specialty coffee tags, purges any legacy demo records from earlier builds,
/// and deduplicates CloudKit multi-device sync artifacts.
@MainActor
enum SeedDataService {
    private static let demoPurgedKey = "com.kay.coffiemap.purgedLegacyDemoData.v1"

    static func bootstrap(context: ModelContext) {
        ensureBuiltInTags(context: context)
        purgeLegacyDemoDataIfNeeded(context: context)
    }

    static func ensureBuiltInTags(context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<CafeTag>())) ?? []
        let existingKeys = Set(existing.map(\.key))
        var inserted = false

        for def in BuiltInTagCatalog.all where !existingKeys.contains(def.key) {
            let tag = CafeTag(
                key: def.key,
                displayName: def.displayName,
                category: def.category,
                sfSymbol: def.sfSymbol,
                isBuiltIn: true
            )
            context.insert(tag)
            inserted = true
        }
        if inserted {
            try? context.save()
        }
    }

    /// Cleanly removes starter demo cafes/check-ins/lists/routes from earlier preview builds
    /// while preserving every cafe, check-in, and list created by the user.
    static func purgeLegacyDemoDataIfNeeded(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: demoPurgedKey) else { return }

        let spots = (try? context.fetch(FetchDescriptor<CafeSpot>())) ?? []
        for spot in spots where spot.isSeedData && spot.seedPackId == "starter-cities-v1" {
            context.delete(spot)
        }

        let legacyListTitles: Set<String> = [
            "上海法租界手冲与特调巡礼",
            "周末带电脑安静写代码的馆子"
        ]
        let lists = (try? context.fetch(FetchDescriptor<CafeList>())) ?? []
        for list in lists where legacyListTitles.contains(list.title) {
            context.delete(list)
        }

        let routes = (try? context.fetch(FetchDescriptor<CitywalkRoute>())) ?? []
        for route in routes where route.title == "太原路—安福路半日咖啡漫步" {
            context.delete(route)
        }

        try? context.save()
        UserDefaults.standard.set(true, forKey: demoPurgedKey)
    }

    /// Prevents duplicate built-in tags or duplicate spots when two fresh devices sync via CloudKit.
    static func deduplicateCloudSyncArtifacts(context: ModelContext) {
        var didMutate = false

        // 1. Merge duplicate CafeTag records sharing the same canonical key
        let tags = (try? context.fetch(FetchDescriptor<CafeTag>())) ?? []
        let tagsByKey = Dictionary(grouping: tags) { $0.key }
        for (key, group) in tagsByKey where !key.isEmpty && group.count > 1 {
            let sorted = group.sorted { $0.id.uuidString < $1.id.uuidString }
            guard let canonical = sorted.first else { continue }
            for dup in sorted.dropFirst() {
                for spot in (dup.spots ?? []) {
                    var current = spot.tags ?? []
                    if !current.contains(where: { $0.id == canonical.id }) {
                        current.append(canonical)
                    }
                    current.removeAll { $0.id == dup.id }
                    spot.tags = current
                }
                context.delete(dup)
                didMutate = true
            }
        }

        // 2. Merge duplicate cafes sharing the same seedPackId + name (if any)
        let spots = (try? context.fetch(FetchDescriptor<CafeSpot>())) ?? []
        let seedSpots = spots.filter { $0.isSeedData && ($0.seedPackId?.isEmpty == false) }
        let groupedSeeds = Dictionary(grouping: seedSpots) { "\($0.seedPackId ?? "")|\($0.name)" }
        for (_, group) in groupedSeeds where group.count > 1 {
            let sorted = group.sorted { lhs, rhs in
                if lhs.visitCount != rhs.visitCount { return lhs.visitCount > rhs.visitCount }
                if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite && !rhs.isFavorite }
                return lhs.createdAt < rhs.createdAt
            }
            guard let canonical = sorted.first else { continue }
            for dup in sorted.dropFirst() {
                for checkIn in (dup.checkIns ?? []) {
                    checkIn.spot = canonical
                }
                for item in (dup.listItems ?? []) {
                    item.spot = canonical
                }
                for stop in (dup.citywalkStops ?? []) {
                    stop.spot = canonical
                }
                if dup.userStatus == .visited { canonical.userStatus = .visited }
                if dup.isFavorite { canonical.isFavorite = true }
                context.delete(dup)
                didMutate = true
            }
        }

        if didMutate {
            try? context.save()
        }
    }
}
