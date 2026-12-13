import SwiftUI

// MARK: - Cafe Status Enums
enum CafeUserStatus: String, CaseIterable, Codable, Sendable {
    case none
    case wishlist
    case visited

    var displayName: String {
        switch self {
        case .none: "发现"
        case .wishlist: "想去"
        case .visited: "已打卡"
        }
    }
}

enum CafeBusinessStatus: String, CaseIterable, Codable, Sendable {
    case active
    case temporarilyClosed
    case permanentlyClosed
    case relocated

    var displayName: String {
        switch self {
        case .active: "正常营业"
        case .temporarilyClosed: "暂停营业"
        case .permanentlyClosed: "已歇业"
        case .relocated: "已搬迁"
        }
    }
}

enum CoordinateSource: String, Codable, Sendable {
    case appleMapKit
    case wgs84
    case gcj02
}

enum MapLayerMode: String, CaseIterable, Identifiable, Sendable {
    case allVisible
    case personalOnly
    case wishlistOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allVisible: "全部可见"
        case .personalOnly: "仅看我的地图"
        case .wishlistOnly: "想去待拔草"
        }
    }

    var sfSymbol: String {
        switch self {
        case .allVisible: "map"
        case .personalOnly: "person.crop.circle"
        case .wishlistOnly: "bookmark.fill"
        }
    }
}

// MARK: - Specialty Coffee Tag Categories
enum CafeTagCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case brew
    case roast
    case workspace
    case friendly
    case vibe
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brew: "出品专长"
        case .roast: "烘焙风格"
        case .workspace: "办公空间"
        case .friendly: "特色友好"
        case .vibe: "空间调性"
        case .custom: "自定义标签"
        }
    }

    /// Per PRD: brew/roast/vibe use OR within category; workspace/friendly/custom use AND.
    var usesAndWithinCategory: Bool {
        switch self {
        case .workspace, .friendly, .custom: true
        case .brew, .roast, .vibe: false
        }
    }
}

struct BuiltInTagDefinition: Identifiable, Sendable {
    let key: String
    let displayName: String
    let category: CafeTagCategory
    let sfSymbol: String
    let isQuickFilter: Bool

    var id: String { key }
}

enum BuiltInTagCatalog {
    static let all: [BuiltInTagDefinition] = [
        // 出品专长
        .init(key: "brew.pourover", displayName: "手冲", category: .brew, sfSymbol: "drop.fill", isQuickFilter: true),
        .init(key: "brew.soe", displayName: "意式 / SOE", category: .brew, sfSymbol: "cup.and.saucer.fill", isQuickFilter: false),
        .init(key: "brew.special", displayName: "创意特调", category: .brew, sfSymbol: "sparkles", isQuickFilter: true),
        .init(key: "brew.coldbrew", displayName: "冷萃 / 冰滴", category: .brew, sfSymbol: "snowflake", isQuickFilter: false),
        .init(key: "brew.roastery", displayName: "自烘焙", category: .brew, sfSymbol: "flame.fill", isQuickFilter: false),
        .init(key: "brew.pastry", displayName: "甜品出色", category: .brew, sfSymbol: "birthday.cake.fill", isQuickFilter: false),

        // 烘焙风格
        .init(key: "roast.light", displayName: "浅烘", category: .roast, sfSymbol: "sun.max.fill", isQuickFilter: true),
        .init(key: "roast.medium", displayName: "中浅 / 中烘", category: .roast, sfSymbol: "circle.lefthalf.filled", isQuickFilter: false),
        .init(key: "roast.dark", displayName: "中深 / 深烘", category: .roast, sfSymbol: "moon.fill", isQuickFilter: false),

        // 办公空间
        .init(key: "space.outlets", displayName: "插座充足", category: .workspace, sfSymbol: "powerplug.fill", isQuickFilter: true),
        .init(key: "space.wifi", displayName: "高速 WiFi", category: .workspace, sfSymbol: "wifi", isQuickFilter: false),
        .init(key: "space.quiet", displayName: "安静办公", category: .workspace, sfSymbol: "laptopcomputer", isQuickFilter: true),
        .init(key: "space.outdoor", displayName: "户外座位", category: .workspace, sfSymbol: "tree.fill", isQuickFilter: false),
        .init(key: "space.takeaway", displayName: "社区外带", category: .workspace, sfSymbol: "takeoutbag.and.cup.and.straw.fill", isQuickFilter: false),

        // 特色友好
        .init(key: "friendly.pet", displayName: "宠物友好", category: .friendly, sfSymbol: "pawprint.fill", isQuickFilter: true),
        .init(key: "friendly.daynight", displayName: "早C晚A", category: .friendly, sfSymbol: "wineglass.fill", isQuickFilter: false),
        .init(key: "friendly.latenight", displayName: "深夜营业", category: .friendly, sfSymbol: "moon.stars.fill", isQuickFilter: false),
        .init(key: "friendly.parking", displayName: "停车方便", category: .friendly, sfSymbol: "parkingsign.circle.fill", isQuickFilter: false),

        // 空间调性
        .init(key: "vibe.minimal", displayName: "极简工业", category: .vibe, sfSymbol: "square.grid.2x2", isQuickFilter: false),
        .init(key: "vibe.wood", displayName: "日系原木", category: .vibe, sfSymbol: "leaf.fill", isQuickFilter: false),
        .init(key: "vibe.vintage", displayName: "复古社区", category: .vibe, sfSymbol: "clock.fill", isQuickFilter: false),
        .init(key: "vibe.garden", displayName: "绿植庭院", category: .vibe, sfSymbol: "camera.macro", isQuickFilter: false),
        .init(key: "vibe.photogenic", displayName: "拍照出片", category: .vibe, sfSymbol: "camera.fill", isQuickFilter: false)
    ]

    static func definition(for key: String) -> BuiltInTagDefinition? {
        all.first { $0.key == key }
    }
}

// MARK: - Brew Method & Physics Bean Skin
enum BeanSkin: String, CaseIterable, Sendable {
    case lightRoast    // 浅烘手冲金琥珀豆
    case darkRoast     // 意式/美式深烘棕豆
    case latteSwirl    // 拿铁/Dirty 燕麦拉花豆
    case specialCitrus // 创意特调/冷萃琥珀柑橘豆

    var displayName: String {
        switch self {
        case .lightRoast: "浅烘手冲豆"
        case .darkRoast: "深烘浓缩豆"
        case .latteSwirl: "奶泡拿铁豆"
        case .specialCitrus: "特调风味豆"
        }
    }
}

enum BrewMethod: String, CaseIterable, Identifiable, Codable, Sendable {
    case pourover
    case latte
    case americano
    case dirty
    case special
    case flatWhite
    case coldbrew
    case espresso
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pourover: "手冲"
        case .latte: "拿铁"
        case .americano: "美式"
        case .dirty: "Dirty"
        case .special: "特调"
        case .flatWhite: "澳白"
        case .coldbrew: "冷萃"
        case .espresso: "意式浓缩"
        case .other: "其他"
        }
    }

    var sfSymbol: String {
        switch self {
        case .pourover: "drop.fill"
        case .latte, .flatWhite: "cup.and.saucer.fill"
        case .americano, .espresso: "mug.fill"
        case .dirty: "circle.bottomhalf.filled"
        case .special: "sparkles"
        case .coldbrew: "snowflake"
        case .other: "cup.and.saucer"
        }
    }

    func beanSkin(roastLevel: Int?) -> BeanSkin {
        switch self {
        case .pourover:
            if let roastLevel, roastLevel >= 4 { return .darkRoast }
            return .lightRoast
        case .special, .coldbrew:
            return .specialCitrus
        case .latte, .dirty, .flatWhite:
            return .latteSwirl
        case .americano, .espresso, .other:
            if let roastLevel, roastLevel <= 2 { return .lightRoast }
            return .darkRoast
        }
    }
}

enum DrinkTemperature: String, CaseIterable, Identifiable, Codable, Sendable {
    case iced
    case hot

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .iced: "冰"
        case .hot: "热"
        }
    }
}

// MARK: - SCA-Inspired 7 Flavor Families
enum FlavorFamily: String, CaseIterable, Identifiable, Sendable {
    case floral
    case citrus
    case berryStone
    case sweet
    case nuttyCocoa
    case fermented
    case teaHerb

    var id: String { rawValue }

    var title: String {
        switch self {
        case .floral: "花香系"
        case .citrus: "柑橘果酸"
        case .berryStone: "莓果核果"
        case .sweet: "甜感糖浆"
        case .nuttyCocoa: "坚果可可"
        case .fermented: "酒香发酵"
        case .teaHerb: "茶感草本"
        }
    }

    var color: Color {
        switch self {
        case .floral: Color(hex: 0xC06C84)
        case .citrus: Color(hex: 0xD9822B)
        case .berryStone: Color(hex: 0x9B4D6B)
        case .sweet: Color(hex: 0xC48F35)
        case .nuttyCocoa: Color(hex: 0x7A4E31)
        case .fermented: Color(hex: 0x7D445E)
        case .teaHerb: Color(hex: 0x537A5A)
        }
    }
}

struct FlavorNote: Identifiable, Hashable, Sendable {
    let key: String
    let displayName: String
    let family: FlavorFamily

    var id: String { key }
}

enum FlavorCatalog {
    static let all: [FlavorNote] = [
        // 花香系
        .init(key: "floral.jasmine", displayName: "茉莉花", family: .floral),
        .init(key: "floral.white", displayName: "白花", family: .floral),
        .init(key: "floral.rose", displayName: "玫瑰", family: .floral),
        .init(key: "floral.chamomile", displayName: "洋甘菊", family: .floral),
        .init(key: "floral.orangeblossom", displayName: "橙花", family: .floral),

        // 柑橘果酸
        .init(key: "citrus.lemon", displayName: "柠檬", family: .citrus),
        .init(key: "citrus.grapefruit", displayName: "西柚", family: .citrus),
        .init(key: "citrus.orange", displayName: "甜橙", family: .citrus),
        .init(key: "citrus.bergamot", displayName: "佛手柑", family: .citrus),
        .init(key: "citrus.lime", displayName: "青柠", family: .citrus),

        // 莓果核果
        .init(key: "berry.blueberry", displayName: "蓝莓", family: .berryStone),
        .init(key: "berry.strawberry", displayName: "草莓", family: .berryStone),
        .init(key: "berry.peach", displayName: "白桃", family: .berryStone),
        .init(key: "berry.apricot", displayName: "杏子", family: .berryStone),
        .init(key: "berry.passionfruit", displayName: "百香果", family: .berryStone),
        .init(key: "berry.tropical", displayName: "热带水果", family: .berryStone),

        // 甜感糖浆
        .init(key: "sweet.honey", displayName: "蜂蜜", family: .sweet),
        .init(key: "sweet.caramel", displayName: "焦糖", family: .sweet),
        .init(key: "sweet.brownsugar", displayName: "黑糖", family: .sweet),
        .init(key: "sweet.toffee", displayName: "太妃糖", family: .sweet),
        .init(key: "sweet.cane", displayName: "甘蔗甜", family: .sweet),

        // 坚果可可
        .init(key: "nutty.hazelnut", displayName: "烤榛果", family: .nuttyCocoa),
        .init(key: "nutty.almond", displayName: "杏仁", family: .nuttyCocoa),
        .init(key: "nutty.darkchoc", displayName: "黑巧克力", family: .nuttyCocoa),
        .init(key: "nutty.milkchoc", displayName: "牛奶巧克力", family: .nuttyCocoa),
        .init(key: "nutty.cream", displayName: "奶油顺滑", family: .nuttyCocoa),

        // 酒香发酵
        .init(key: "ferment.rum", displayName: "朗姆酒", family: .fermented),
        .init(key: "ferment.wine", displayName: "红酒感", family: .fermented),
        .init(key: "ferment.whiskey", displayName: "威士忌桶", family: .fermented),
        .init(key: "ferment.fruit", displayName: "发酵果香", family: .fermented),

        // 茶感草本
        .init(key: "tea.black", displayName: "红茶感", family: .teaHerb),
        .init(key: "tea.oolong", displayName: "乌龙茶", family: .teaHerb),
        .init(key: "tea.green", displayName: "绿茶清香", family: .teaHerb),
        .init(key: "tea.spice", displayName: "辛香料", family: .teaHerb)
    ]

    static func note(for key: String) -> FlavorNote? {
        all.first { $0.key == key }
    }

    static func notes(for family: FlavorFamily) -> [FlavorNote] {
        all.filter { $0.family == family }
    }
}

// MARK: - Currencies
enum CurrencyOption: String, CaseIterable, Identifiable, Sendable {
    case cny = "CNY"
    case jpy = "JPY"
    case usd = "USD"
    case eur = "EUR"
    case hkd = "HKD"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .cny: "¥"
        case .jpy: "JP¥"
        case .usd: "$"
        case .eur: "€"
        case .hkd: "HK$"
        }
    }

    static func symbol(for code: String) -> String {
        CurrencyOption(rawValue: code)?.symbol ?? "¥"
    }
}

// MARK: - Citywalk Enums
enum CitywalkStatus: String, Codable, Sendable {
    case planning
    case active
    case completed
}

enum CitywalkStopStatus: String, Codable, Sendable {
    case pending
    case checkedIn
    case skipped
}
