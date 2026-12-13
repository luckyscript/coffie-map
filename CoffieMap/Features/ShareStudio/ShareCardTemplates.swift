import SwiftUI

enum SharePosterTemplate: String, CaseIterable, Identifiable {
    case thermalReceipt
    case editorialPoster
    case citywalkLongMap
    case monthlyBeanJar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .thermalReceipt: "热敏小票"
        case .editorialPoster: "小红书画报"
        case .citywalkLongMap: "漫步路线"
        case .monthlyBeanJar: "月度豆罐"
        }
    }
}

enum SharePosterPalette: String, CaseIterable, Identifiable {
    case oatLight
    case espressoDark
    case vintageKraft

    var id: String { rawValue }

    var title: String {
        switch self {
        case .oatLight: "燕麦纸白"
        case .espressoDark: "浓缩炭黑"
        case .vintageKraft: "复古牛皮纸"
        }
    }

    var backgroundColor: Color {
        switch self {
        case .oatLight: Color(hex: 0xF4EEE4)
        case .espressoDark: Color(hex: 0x161210)
        case .vintageKraft: Color(hex: 0xE7D7BE)
        }
    }

    var cardColor: Color {
        switch self {
        case .oatLight: Color.white
        case .espressoDark: Color(hex: 0x221C19)
        case .vintageKraft: Color(hex: 0xFAF3E6)
        }
    }

    var primaryText: Color {
        switch self {
        case .oatLight, .vintageKraft: Color(hex: 0x1F1814)
        case .espressoDark: Color(hex: 0xF5EFE6)
        }
    }

    var secondaryText: Color {
        switch self {
        case .oatLight, .vintageKraft: Color(hex: 0x6E6259)
        case .espressoDark: Color(hex: 0xA89C93)
        }
    }

    var accent: Color {
        switch self {
        case .oatLight, .vintageKraft: Color(hex: 0x5C3A21)
        case .espressoDark: Color(hex: 0xE09F4C)
        }
    }
}

enum ShareAspectRatio: String, CaseIterable, Identifiable {
    case portrait3x4
    case square1x1
    case story9x16

    var id: String { rawValue }

    var title: String {
        switch self {
        case .portrait3x4: "3:4 小红书"
        case .square1x1: "1:1 拍立得"
        case .story9x16: "9:16 长图"
        }
    }

    var canvasSize: CGSize {
        switch self {
        case .portrait3x4: CGSize(width: 360, height: 480)
        case .square1x1: CGSize(width: 360, height: 360)
        case .story9x16: CGSize(width: 360, height: 640)
        }
    }
}

struct SharePrivacyOptions: Equatable {
    var showPrice: Bool = false
    var showExactDate: Bool = false
    var showExactAddress: Bool = false
    var showWatermark: Bool = true
}

// MARK: - Template 1: Thermal Receipt / Coffee Bag Label
struct ThermalReceiptCardView: View {
    let record: CheckInRecord
    let palette: SharePosterPalette
    let aspect: ShareAspectRatio
    let privacy: SharePrivacyOptions

    var body: some View {
        let size = aspect.canvasSize
        ZStack {
            palette.backgroundColor

            VStack(spacing: 0) {
                ZigzagEdge(teeth: 18)
                    .fill(palette.cardColor)
                    .frame(height: 8)

                VStack(alignment: .leading, spacing: 11) {
                    VStack(spacing: 3) {
                        Text("COFFIE MAP · TASTING LOG")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(2)
                            .foregroundStyle(palette.secondaryText)
                        Text(record.spot?.name ?? "INDEPENDENT CAFE")
                            .font(.system(size: 18, weight: .bold, design: .serif))
                            .foregroundStyle(palette.primaryText)
                            .multilineTextAlignment(.center)
                        Text(locationText)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .frame(maxWidth: .infinity)

                    dashedDivider

                    receiptRow("DATE", formattedDate)
                    if let drink = record.primaryDrink {
                        receiptRow("DRINK", drink.name)
                        receiptRow("METHOD", "\(drink.brewMethod.displayName) · \(drink.temperature.displayName)")
                        if !drink.beanOrigin.isEmpty {
                            receiptRow("ORIGIN", drink.beanOrigin)
                        }
                        if let roast = drink.roastLevel {
                            HStack {
                                Text("ROAST")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(palette.secondaryText)
                                Spacer()
                                HStack(spacing: 4) {
                                    ForEach(1...5, id: \.self) { i in
                                        Circle()
                                            .fill(i <= roast ? palette.accent : palette.secondaryText.opacity(0.25))
                                            .frame(width: 7, height: 7)
                                    }
                                }
                            }
                        }
                    }

                    if privacy.showPrice, record.computedCost > 0 {
                        receiptRow("TOTAL", "\(CurrencyOption.symbol(for: record.currencyCode)) \(String(format: "%.2f", record.computedCost))")
                    }

                    receiptRow("SCORE", String(format: "★ %.1f / 5.0", record.overallRating))

                    if !record.allFlavorNotes.isEmpty {
                        dashedDivider
                        HStack(spacing: 5) {
                            ForEach(record.allFlavorNotes.prefix(4)) { note in
                                Text("[\(note.displayName)]")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(palette.accent)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                    }

                    if !record.notes.isEmpty {
                        dashedDivider
                        Text("“\(record.notes)”")
                            .font(.system(size: 11, design: .serif))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(3)
                            .lineSpacing(3)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .multilineTextAlignment(.center)
                    }

                    // Barcode decorative footer
                    VStack(spacing: 4) {
                        HStack(spacing: 2) {
                            ForEach(0..<34, id: \.self) { idx in
                                Rectangle()
                                    .fill(palette.primaryText.opacity(0.72))
                                    .frame(width: (idx % 3 == 0 ? 2.5 : (idx % 2 == 0 ? 1.0 : 1.8)), height: 22)
                            }
                        }
                        if privacy.showWatermark {
                            Text("RECORDED WITH COFFIE MAP")
                                .font(.system(size: 8, design: .monospaced))
                                .tracking(1.6)
                                .foregroundStyle(palette.secondaryText)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .background(palette.cardColor)

                ZigzagEdge(teeth: 18)
                    .fill(palette.cardColor)
                    .frame(height: 8)
                    .rotationEffect(.degrees(180))
            }
            .frame(width: 288)
            .shadow(color: Color.black.opacity(0.14), radius: 14, y: 8)
        }
        .frame(width: size.width, height: size.height)
    }

    private var dashedDivider: some View {
        Rectangle()
            .stroke(style: StrokeStyle(lineWidth: 0.8, dash: [4, 3]))
            .foregroundStyle(palette.secondaryText.opacity(0.45))
            .frame(height: 1)
    }

    private func receiptRow(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(palette.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
        }
    }

    private var locationText: String {
        if privacy.showExactAddress {
            return record.spot?.localizedAddress ?? record.spot?.regionSummary ?? ""
        }
        return record.spot?.regionSummary ?? "CITY COFFEE"
    }

    private var formattedDate: String {
        let f = DateFormatter()
        f.dateFormat = privacy.showExactDate ? "yyyy.MM.dd HH:mm" : "yyyy.MM"
        return f.string(from: record.visitedAt)
    }
}

// MARK: - Template 2: Xiaohongshu / Kinfolk Editorial 3:4 Poster with Mini Map Inset
struct EditorialMagazinePosterView: View {
    let record: CheckInRecord
    let mapSnapshot: UIImage?
    let palette: SharePosterPalette
    let aspect: ShareAspectRatio
    let privacy: SharePrivacyOptions

    var body: some View {
        let size = aspect.canvasSize
        let photoHeight = size.height * (aspect == .square1x1 ? 0.56 : 0.62)

        ZStack {
            palette.backgroundColor

            VStack(alignment: .leading, spacing: 0) {
                // Hero real photograph with embedded mini neighborhood map
                ZStack(alignment: .bottomTrailing) {
                    if let data = record.coverPhoto?.imageData ?? record.coverPhoto?.thumbnailData,
                       let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width - 32, height: photoHeight)
                            .clipped()
                    } else {
                        LinearGradient(
                            colors: [palette.accent.opacity(0.45), palette.cardColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: size.width - 32, height: photoHeight)
                    }

                    // Embedded MKMapSnapshotter Mini Map Card
                    if let mapSnapshot {
                        ZStack {
                            Image(uiImage: mapSnapshot)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 74, height: 74)
                                .clipped()
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        }
                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white, lineWidth: 2.5))
                        .shadow(color: Color.black.opacity(0.24), radius: 6, y: 3)
                        .padding(10)
                    }
                }
                .clipShape(.rect(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(record.spot?.name ?? "独立咖啡馆")
                            .font(.system(size: 20, weight: .bold, design: .serif))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                        Spacer()
                        Text(String(format: "★ %.1f", record.overallRating))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: 0xD48B3B))
                    }

                    Text("\(locationText) · \(record.primaryDrink?.name ?? "手冲")\(priceSuffix)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)

                    if !record.allFlavorNotes.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(record.allFlavorNotes.prefix(3)) { note in
                                Text(note.displayName)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(palette.accent.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                    }

                    if !record.notes.isEmpty && aspect != .square1x1 {
                        Text(record.notes)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.primaryText.opacity(0.86))
                            .lineLimit(2)
                            .lineSpacing(2)
                    }

                    Spacer(minLength: 0)

                    HStack {
                        Text(formattedDate)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        if privacy.showWatermark {
                            Text("COFFIE MAP · 啡迹")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.secondaryText)
                        }
                    }
                }
                .padding(.top, 12)
            }
            .padding(16)
            .background(palette.cardColor)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .padding(12)
            .shadow(color: Color.black.opacity(0.1), radius: 12, y: 6)
        }
        .frame(width: size.width, height: size.height)
    }

    private var locationText: String {
        privacy.showExactAddress
            ? (record.spot?.localizedAddress ?? "")
            : (record.spot?.regionSummary ?? "")
    }

    private var priceSuffix: String {
        guard privacy.showPrice, record.computedCost > 0 else { return "" }
        return " · \(CurrencyOption.symbol(for: record.currencyCode))\(Int(record.computedCost))"
    }

    private var formattedDate: String {
        let f = DateFormatter()
        f.dateFormat = privacy.showExactDate ? "yyyy.MM.dd" : "yyyy.MM"
        return f.string(from: record.visitedAt)
    }
}

// MARK: - Template 3: Citywalk Route Summary Long Poster
struct CitywalkRoutePosterView: View {
    let route: CitywalkRoute
    let mapSnapshot: UIImage?
    let palette: SharePosterPalette
    let aspect: ShareAspectRatio
    let privacy: SharePrivacyOptions

    var body: some View {
        let size = aspect.canvasSize
        ZStack {
            palette.backgroundColor

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("COFFEE CITYWALK ARCHIVE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(2)
                        .foregroundStyle(palette.accent)
                    Text(route.title)
                        .font(.system(size: 21, weight: .bold, design: .serif))
                        .foregroundStyle(palette.primaryText)
                    HStack(spacing: 12) {
                        Text("\(route.sortedStops.count) 家馆子")
                        Text(String(format: "%.1f km", max(0.3, route.estimatedDistanceMeters / 1000.0)))
                        Text("\(max(10, Int(route.estimatedWalkingSeconds / 60))) 分钟步行")
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.secondaryText)
                }

                if let mapSnapshot {
                    Image(uiImage: mapSnapshot)
                        .resizable()
                        .scaledToFill()
                        .frame(height: size.height * 0.42)
                        .clipShape(.rect(cornerRadius: 16, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(palette.accent.opacity(0.14))
                        .frame(height: size.height * 0.36)
                        .overlay(
                            Image(systemName: "map.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(palette.accent)
                        )
                }

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(route.sortedStops.enumerated()), id: \.element.id) { idx, stop in
                        if let spot = stop.spot {
                            HStack(spacing: 8) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(palette.accent)
                                    .clipShape(Circle())
                                Text(spot.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Spacer()
                                if let rating = spot.averageRating {
                                    Text(String(format: "★ %.1f", rating))
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color(hex: 0xD48B3B))
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                if privacy.showWatermark {
                    Text("COFFIE MAP · WALKED & BREWED")
                        .font(.system(size: 9, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(palette.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(18)
            .background(palette.cardColor)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .padding(14)
        }
        .frame(width: size.width, height: size.height)
    }
}

// MARK: - Template 4: Monthly Bean Jar Poster
struct MonthlyJarPosterView: View {
    let year: Int
    let month: Int
    let checkIns: [CheckInRecord]
    let palette: SharePosterPalette
    let aspect: ShareAspectRatio
    let privacy: SharePrivacyOptions

    var body: some View {
        let size = aspect.canvasSize
        let dna = BadgeEngine.buildFlavorDNA(from: checkIns)

        ZStack {
            palette.backgroundColor

            VStack(spacing: 14) {
                VStack(spacing: 3) {
                    Text(String(format: "%04d · %02d MONTHLY BEAN JAR", year, month))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.8)
                        .foregroundStyle(palette.secondaryText)
                    Text("本月收集了 \(checkIns.count) 颗咖啡记忆")
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(palette.primaryText)
                }

                // Stylized static glass jar packed with colored beans for clean ImageRenderer output
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0xB88B5A))
                        .frame(width: 112, height: 15)
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(palette.backgroundColor.opacity(0.65))
                            .overlay(
                                RoundedRectangle(cornerRadius: 26, style: .continuous)
                                    .strokeBorder(palette.primaryText.opacity(0.18), lineWidth: 2)
                            )
                        // Packed bean tokens
                        FlowLayout(spacing: 6) {
                            ForEach(checkIns.prefix(30)) { record in
                                Capsule()
                                    .fill(beanColor(for: record.beanSkin))
                                    .frame(width: 24, height: 17)
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8)
                                    )
                            }
                        }
                        .padding(14)
                    }
                    .frame(width: 190, height: 175)
                }

                Text(dna.headline)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accent)

                if !dna.topFlavors.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(dna.topFlavors.prefix(4), id: \.note.key) { item in
                            Text(item.note.displayName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(palette.backgroundColor)
                                .clipShape(Capsule())
                        }
                    }
                }

                Spacer(minLength: 0)

                if privacy.showWatermark {
                    Text("COFFIE MAP · 啡迹")
                        .font(.system(size: 9, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(palette.secondaryText)
                }
            }
            .padding(20)
            .background(palette.cardColor)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .padding(14)
        }
        .frame(width: size.width, height: size.height)
    }

    private func beanColor(for skin: BeanSkin) -> Color {
        switch skin {
        case .lightRoast: Color(hex: 0xC68A4F)
        case .darkRoast: Color(hex: 0x4A2B18)
        case .latteSwirl: Color(hex: 0xDFC7AA)
        case .specialCitrus: Color(hex: 0xE28E3B)
        }
    }
}

private struct ZigzagEdge: Shape {
    let teeth: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = rect.width / CGFloat(teeth)
        path.move(to: CGPoint(x: 0, y: rect.maxY))
        for i in 0..<teeth {
            let xMid = (CGFloat(i) + 0.5) * step
            let xEnd = CGFloat(i + 1) * step
            path.addLine(to: CGPoint(x: xMid, y: rect.minY))
            path.addLine(to: CGPoint(x: xEnd, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}
