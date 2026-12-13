import Foundation
import SwiftData

struct PassportBadgeDefinition: Identifiable, Sendable {
    let key: String
    let title: String
    let subtitle: String
    let category: String
    let sfSymbol: String
    let accentHex: UInt32
    let targetValue: Int

    var id: String { key }
}

struct EvaluatedBadge: Identifiable, Sendable {
    let definition: PassportBadgeDefinition
    let currentValue: Int
    let isUnlocked: Bool

    var id: String { definition.key }

    var progress: Double {
        guard definition.targetValue > 0 else { return 1.0 }
        return min(1.0, Double(currentValue) / Double(definition.targetValue))
    }
}

struct FlavorDNAProfile: Sendable {
    let headline: String
    let summary: String
    let topFlavors: [(note: FlavorNote, count: Int)]
    let topBrewMethod: BrewMethod?
    let averageRoast: Double?
}

/// Evaluates the 12 Coffee Passport milestone badges & Flavor DNA insight profile.
enum BadgeEngine {
    static let catalog: [PassportBadgeDefinition] = [
        .init(key: "first_crema", title: "第一口油脂", subtitle: "完成首次咖啡打卡", category: "里程碑", sfSymbol: "cup.and.saucer.fill", accentHex: 0x5C3A21, targetValue: 1),
        .init(key: "regular_20", title: "咖啡常客", subtitle: "累计记录 20 次打卡", category: "里程碑", sfSymbol: "flame.fill", accentHex: 0xB87A45, targetValue: 20),
        .init(key: "club_100", title: "百杯俱乐部", subtitle: "累计品尝 100 杯咖啡", category: "里程碑", sfSymbol: "crown.fill", accentHex: 0xD48B3B, targetValue: 100),

        .init(key: "local_5", title: "街区熟客", subtitle: "探访 5 家不同咖啡馆", category: "空间探索", sfSymbol: "mappin.and.ellipse", accentHex: 0x3B7A57, targetValue: 5),
        .init(key: "city_10", title: "同城十馆", subtitle: "在单座城市打卡 10 家馆子", category: "空间探索", sfSymbol: "building.2.fill", accentHex: 0x5C3A21, targetValue: 10),
        .init(key: "cross_city_3", title: "跨城漫游", subtitle: "点亮 3 座不同城市", category: "空间探索", sfSymbol: "tram.fill", accentHex: 0xC06C84, targetValue: 3),
        .init(key: "global_2", title: "环球咖客", subtitle: "在 2 个不同国家/地区打卡", category: "空间探索", sfSymbol: "globe.asia.australia.fill", accentHex: 0x537A5A, targetValue: 2),

        .init(key: "pourover_5", title: "手冲发烧友", subtitle: "记录 5 杯精品手冲", category: "风味猎人", sfSymbol: "drop.fill", accentHex: 0xD9822B, targetValue: 5),
        .init(key: "special_5", title: "特调收藏家", subtitle: "记录 5 杯创意特调", category: "风味猎人", sfSymbol: "sparkles", accentHex: 0x9B4D6B, targetValue: 5),
        .init(key: "origins_5", title: "产区巡礼", subtitle: "集齐 5 个咖啡产区风味", category: "风味猎人", sfSymbol: "leaf.fill", accentHex: 0x7A4E31, targetValue: 5),

        .init(key: "nomad_3", title: "游牧办公家", subtitle: "打卡 3 家办公友好馆子", category: "生活方式", sfSymbol: "laptopcomputer", accentHex: 0x4A6B82, targetValue: 3),
        .init(key: "citywalk_1", title: "Citywalk 达人", subtitle: "完整走完 1 条咖啡漫步路线", category: "生活方式", sfSymbol: "figure.walk", accentHex: 0x3B7A57, targetValue: 1)
    ]

    static func evaluate(
        spots: [CafeSpot],
        checkIns: [CheckInRecord],
        routes: [CitywalkRoute]
    ) -> [EvaluatedBadge] {
        let visitedSpots = spots.filter { $0.userStatus == .visited || $0.visitCount > 0 }
        let allDrinks = checkIns.flatMap(\.sortedDrinks)
        let cupCount = max(checkIns.count, allDrinks.count)

        let cities = Set(visitedSpots.map(\.city).filter { !$0.isEmpty })
        let countries = Set(visitedSpots.map(\.countryCode).filter { !$0.isEmpty })
        var cityShopCounts: [String: Int] = [:]
        for s in visitedSpots where !s.city.isEmpty {
            cityShopCounts[s.city, default: 0] += 1
        }
        let maxSingleCityShops = cityShopCounts.values.max() ?? 0

        let pourOverCount = allDrinks.filter { $0.brewMethod == .pourover }.count
        let specialCount = allDrinks.filter { $0.brewMethod == .special }.count
        let origins = Set(allDrinks.map { $0.beanOrigin.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        let workFriendlyVisited = visitedSpots.filter {
            $0.tagKeys.contains("space.outlets") || $0.tagKeys.contains("space.quiet") || $0.tagKeys.contains("space.wifi")
        }.count
        let completedWalks = routes.filter { $0.status == .completed }.count

        let values: [String: Int] = [
            "first_crema": checkIns.count,
            "regular_20": checkIns.count,
            "club_100": cupCount,
            "local_5": visitedSpots.count,
            "city_10": maxSingleCityShops,
            "cross_city_3": cities.count,
            "global_2": countries.count,
            "pourover_5": pourOverCount,
            "special_5": specialCount,
            "origins_5": origins.count,
            "nomad_3": workFriendlyVisited,
            "citywalk_1": completedWalks
        ]

        return catalog.map { def in
            let current = values[def.key] ?? 0
            return EvaluatedBadge(definition: def, currentValue: current, isUnlocked: current >= def.targetValue)
        }
    }

    static func syncUnlockedBadges(
        spots: [CafeSpot],
        checkIns: [CheckInRecord],
        routes: [CitywalkRoute],
        context: ModelContext
    ) -> [PassportBadgeDefinition] {
        let evaluated = evaluate(spots: spots, checkIns: checkIns, routes: routes)
        let existing = (try? context.fetch(FetchDescriptor<AchievementState>())) ?? []
        let existingKeys = Set(existing.map(\.badgeKey))
        var newlyUnlocked: [PassportBadgeDefinition] = []

        for item in evaluated where item.isUnlocked && !existingKeys.contains(item.definition.key) {
            let state = AchievementState(badgeKey: item.definition.key, unlockedAt: Date(), isNotified: true)
            context.insert(state)
            newlyUnlocked.append(item.definition)
        }
        if !newlyUnlocked.isEmpty {
            try? context.save()
        }
        return newlyUnlocked
    }

    static func buildFlavorDNA(from checkIns: [CheckInRecord]) -> FlavorDNAProfile {
        let drinks = checkIns.flatMap(\.sortedDrinks)
        var flavorCounts: [String: Int] = [:]
        var brewCounts: [BrewMethod: Int] = [:]
        var roastValues: [Int] = []

        for drink in drinks {
            brewCounts[drink.brewMethod, default: 0] += 1
            if let r = drink.roastLevel { roastValues.append(r) }
            for key in drink.flavorKeys {
                flavorCounts[key, default: 0] += 1
            }
        }

        let topFlavors: [(note: FlavorNote, count: Int)] = flavorCounts
            .compactMap { key, count in
                guard let note = FlavorCatalog.note(for: key) else { return nil }
                return (note, count)
            }
            .sorted { $0.count > $1.count }
            .prefix(6)
            .map { $0 }

        let topBrew = brewCounts.max(by: { $0.value < $1.value })?.key
        let avgRoast = roastValues.isEmpty ? nil : Double(roastValues.reduce(0, +)) / Double(roastValues.count)

        guard !checkIns.isEmpty else {
            return FlavorDNAProfile(
                headline: "等待第一杯风味落笔",
                summary: "记录你的前几杯咖啡后，系统将为你提炼专属烘焙偏好与风味雷达画像。",
                topFlavors: [],
                topBrewMethod: nil,
                averageRoast: nil
            )
        }

        let roastPersona: String = {
            guard let avgRoast else { return "随性探索的咖啡漫游者" }
            if avgRoast <= 2.3 { return "偏爱浅烘花果酸香的风味猎人" }
            if avgRoast <= 3.5 { return "追求平衡甜感与醇厚的风味鉴赏家" }
            return "钟情深烘黑巧与浓郁油脂的浓缩派"
        }()

        let flavorListText = topFlavors.prefix(3).map { "「\($0.note.displayName)」" }.joined()
        let brewPhrase = topBrew.map { "最常点 \($0.displayName)" } ?? "口味多元"
        let summary = flavorListText.isEmpty
            ? "你\(brewPhrase)，继续补充风味标签即可解锁更精准的个人品味图谱。"
            : "你\(brewPhrase)，在杯中最常捕捉到 \(flavorListText) 等迷人调性。"

        return FlavorDNAProfile(
            headline: roastPersona,
            summary: summary,
            topFlavors: topFlavors,
            topBrewMethod: topBrew,
            averageRoast: avgRoast
        )
    }
}
