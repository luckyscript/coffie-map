import SwiftUI
import UIKit

/// Oat Milk Light / Espresso Dark semantic color system
enum CoffeeTheme {
    // MARK: - Semantic Adaptive Colors
    static let canvas = Color.adaptive(light: 0xFAF7F2, dark: 0x120F0D)
    static let surface = Color.adaptive(light: 0xFFFFFF, dark: 0x1E1916)
    static let surfaceSecondary = Color.adaptive(light: 0xF2ECE3, dark: 0x29221E)
    static let borderSubtle = Color.adaptive(light: 0xE6DDD0, dark: 0x352C26)
    static let textPrimary = Color.adaptive(light: 0x1F1814, dark: 0xF5EFE6)
    static let textSecondary = Color.adaptive(light: 0x6E6259, dark: 0xA89C93)
    static let roastAccent = Color.adaptive(light: 0x5C3A21, dark: 0xE09F4C)
    static let caramel = Color.adaptive(light: 0xD48B3B, dark: 0xF0B66A)
    static let openGreen = Color.adaptive(light: 0x3B7A57, dark: 0x6DB88B)
    static let closedRed = Color.adaptive(light: 0xA64B3C, dark: 0xE07A68)
    static let kraftPaper = Color(hex: 0xEFE5D4)

    // MARK: - Roast 5-Step Palette
    static let roastPalette: [Color] = [
        Color(hex: 0xD9A773), // 1 极浅烘
        Color(hex: 0xB87A45), // 2 浅烘
        Color(hex: 0x8C5327), // 3 中烘
        Color(hex: 0x5C3317), // 4 中深烘
        Color(hex: 0x331B0E)  // 5 深烘
    ]

    static func roastColor(for level: Int) -> Color {
        let clamped = max(1, min(5, level))
        return roastPalette[clamped - 1]
    }

    // MARK: - Typography Helpers
    static func editorialTitle(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }

    static func cardTitle(_ size: CGFloat = 17) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }

    static func metricNumber(_ size: CGFloat = 26) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    static func receiptMono(_ size: CGFloat = 12) -> Font {
        .system(size: size, weight: .regular, design: .monospaced)
    }

    // MARK: - Layout Tokens
    static let cardCornerRadius: CGFloat = 20
    static let subCardCornerRadius: CGFloat = 14
    static let pagePadding: CGFloat = 16
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex & 0xFF0000) >> 16) / 255.0
        let g = Double((hex & 0x00FF00) >> 8) / 255.0
        let b = Double(hex & 0x0000FF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traitCollection in
            let hex = traitCollection.userInterfaceStyle == .dark ? dark : light
            let r = CGFloat((hex & 0xFF0000) >> 16) / 255.0
            let g = CGFloat((hex & 0x00FF00) >> 8) / 255.0
            let b = CGFloat(hex & 0x0000FF) / 255.0
            return UIColor(red: r, green: g, blue: b, alpha: 1.0)
        })
    }

    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        if cleaned.count == 6 {
            self.init(hex: UInt32(int))
        } else {
            self = CoffeeTheme.roastAccent
        }
    }
}

enum AppAppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "燕麦奶白"
        case .dark: "浓缩炭黑"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
