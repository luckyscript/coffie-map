import CoreLocation
import MapKit
import PhotosUI
import SwiftData
import SwiftUI

private struct DraftDrink: Identifiable {
    let id = UUID()
    var name: String = ""
    var brewMethod: BrewMethod = .pourover
    var priceText: String = ""
    var temperature: DrinkTemperature = .iced
    var beanOrigin: String = ""
    var beanVariety: String = ""
    var processMethod: String = ""
    var roastLevel: Int? = 2
    var flavorKeys: Set<String> = []
}

private struct DraftPhoto: Identifiable {
    let id = UUID()
    let fullData: Data
    let thumbnailData: Data
    var isCover: Bool
    let capturedAt: Date?
    let exifLat: Double?
    let exifLon: Double?
}

private struct EXIFSuggestion {
    let date: Date?
    let matchedSpot: CafeSpot?
    let description: String
}

/// Progressive-disclosure Check-In Editor: <=3 steps in Quick Mode, expandable SCA Deep Tasting Drawer.
struct CheckInEditorSheet: View {
    let launchContext: CheckInLaunchContext
    let locationManager: LocationManager

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    @Query(sort: \CafeSpot.name) private var allSpots: [CafeSpot]
    @Query(sort: \CafeTag.displayName) private var allTags: [CafeTag]
    @Query(sort: \CheckInRecord.visitedAt, order: .reverse) private var allCheckIns: [CheckInRecord]
    @Query(sort: \CitywalkRoute.createdAt, order: .reverse) private var allRoutes: [CitywalkRoute]

    @State private var selectedSpot: CafeSpot?
    @State private var customNewSpotName: String = ""
    @State private var customNewSpotCity: String = ""
    @State private var isCreatingCustomSpot = false
    @State private var isShowingSpotPicker = false

    @State private var visitedAt: Date = Date()
    @State private var overallRating: Double = 4.5
    @State private var currencyCode: String = "CNY"
    @State private var notes: String = ""
    @State private var focusDurationSeconds: Int?

    @State private var drinks: [DraftDrink] = [DraftDrink(name: "手冲单品", brewMethod: .pourover, priceText: "42")]
    @State private var activeDrinkIndex: Int = 0
    @State private var photos: [DraftPhoto] = []
    @State private var pickerItems: [PhotosPickerItem] = []

    // Deep Tasting Drawer
    @State private var isDeepDrawerExpanded = false
    @State private var selectedFlavorFamily: FlavorFamily = .floral
    @State private var flavorRating: Double = 4.5
    @State private var ambianceRating: Double = 4.5
    @State private var workFriendlyRating: Double = 4.0
    @State private var serviceRating: Double = 4.5
    @State private var includeSubRatings = false

    // Quick shop tag suggestion
    @State private var quickTagKeys: Set<String> = []
    @State private var exifSuggestion: EXIFSuggestion?

    private let quickTagCandidates: [(key: String, title: String, symbol: String)] = [
        ("brew.pourover", "手冲", "drop.fill"),
        ("brew.special", "特调", "sparkles"),
        ("space.outlets", "插座充足", "powerplug.fill"),
        ("space.quiet", "安静办公", "laptopcomputer"),
        ("friendly.pet", "宠物友好", "pawprint.fill"),
        ("vibe.photogenic", "拍照出片", "camera.fill")
    ]

    private var canSave: Bool {
        if isCreatingCustomSpot {
            return !customNewSpotName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return selectedSpot != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let exifSuggestion {
                        exifSuggestionBanner(exifSuggestion)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if let focusSeconds = focusDurationSeconds, focusSeconds > 0 {
                        HStack(spacing: 8) {
                            Image(systemName: "timer")
                                .foregroundStyle(CoffeeTheme.roastAccent)
                            Text("已关联本次在店沉浸专注：\(focusSeconds / 60) 分钟")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(CoffeeTheme.textPrimary)
                            Spacer()
                        }
                        .coffeeCard(padding: 12, cornerRadius: 14)
                    }

                    spotAndTimeSection
                    photoStripSection
                    ratingSection
                    quickDrinksSection
                    notesSection
                    quickSpotTagSection
                    deepTastingDrawer
                }
                .padding(16)
                .padding(.bottom, 32)
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle(launchContext.editingRecord == nil ? "记录这一杯" : "编辑打卡手账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveCheckIn()
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(canSave ? CoffeeTheme.roastAccent : CoffeeTheme.textSecondary)
                    .disabled(!canSave)
                }
            }
            .sheet(isPresented: $isShowingSpotPicker) {
                SpotSelectorSheet(
                    spots: allSpots,
                    locationManager: locationManager,
                    selectedSpot: $selectedSpot,
                    isCreatingCustom: $isCreatingCustomSpot
                )
            }
            .onChange(of: pickerItems) { _, newItems in
                Task { await loadPickedPhotos(newItems) }
            }
            .onAppear {
                bootstrapInitialState()
            }
        }
    }

    // MARK: - Sections

    private func exifSuggestionBanner(_ suggestion: EXIFSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundStyle(CoffeeTheme.caramel)
                Text(suggestion.description)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(CoffeeTheme.textPrimary)
            }
            HStack(spacing: 10) {
                Button("一键填入时间与门店") {
                    HapticsManager.shared.success()
                    if let d = suggestion.date { visitedAt = d }
                    if let s = suggestion.matchedSpot {
                        selectedSpot = s
                        isCreatingCustomSpot = false
                    }
                    withAnimation { exifSuggestion = nil }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(CoffeeTheme.roastAccent)
                .clipShape(Capsule())

                Button("忽略") {
                    withAnimation { exifSuggestion = nil }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CoffeeTheme.textSecondary)
            }
        }
        .coffeeCard(padding: 12, cornerRadius: 14)
    }

    private var spotAndTimeSection: some View {
        VStack(spacing: 10) {
            if isCreatingCustomSpot {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("新建未收录门店")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                        Spacer()
                        Button("改选已有门店") {
                            isCreatingCustomSpot = false
                            isShowingSpotPicker = true
                        }
                        .font(.system(size: 12, weight: .semibold))
                    }
                    TextField("输入咖啡馆名称（如：街角快闪咖啡车）", text: $customNewSpotName)
                        .font(.system(size: 15, weight: .medium))
                        .padding(10)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    TextField("所在城市（自动识别当前城市）", text: $customNewSpotCity)
                        .font(.system(size: 14))
                        .padding(10)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(.rect(cornerRadius: 10, style: .continuous))
                }
            } else {
                Button {
                    HapticsManager.shared.lightTap()
                    isShowingSpotPicker = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selectedSpot?.name ?? "选择咖啡馆")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(CoffeeTheme.textPrimary)
                            Text(selectedSpot?.regionSummary ?? "点击搜索或新建门店")
                                .font(.system(size: 12))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                        Spacer()
                        Text("切换")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
            }

            Divider().overlay(CoffeeTheme.borderSubtle.opacity(0.6))

            DatePicker("打卡时间", selection: $visitedAt, displayedComponents: [.date, .hourAndMinute])
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(CoffeeTheme.textPrimary)
                .tint(CoffeeTheme.roastAccent)
        }
        .coffeeCard(padding: 14, cornerRadius: 16)
    }

    private var photoStripSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("探店照片（\(photos.count)/9）")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                Spacer()
                Text("封面图将作为地图拍立得照片气泡")
                    .font(.system(size: 11))
                    .foregroundStyle(CoffeeTheme.textSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    if photos.count < 9 {
                        PhotosPicker(
                            selection: $pickerItems,
                            maxSelectionCount: max(1, 9 - photos.count),
                            matching: .images
                        ) {
                            VStack(spacing: 6) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                Text("添加照片")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                            }
                            .frame(width: 86, height: 86)
                            .background(CoffeeTheme.surface)
                            .clipShape(.rect(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(CoffeeTheme.borderSubtle, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                            )
                        }
                    }

                    ForEach(Array(photos.enumerated()), id: \.element.id) { idx, photo in
                        ZStack(alignment: .topTrailing) {
                            if let uiImage = UIImage(data: photo.thumbnailData) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 86, height: 86)
                                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                                    .overlay(alignment: .bottomLeading) {
                                        Button {
                                            for i in photos.indices {
                                                photos[i].isCover = (i == idx)
                                            }
                                            HapticsManager.shared.selection()
                                        } label: {
                                            Text(photo.isCover ? "封面" : "设封面")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(photo.isCover ? CoffeeTheme.roastAccent : Color.black.opacity(0.55))
                                                .clipShape(Capsule())
                                        }
                                        .padding(5)
                                    }
                            }

                            Button {
                                photos.remove(at: idx)
                                if !photos.contains(where: \.isCover), !photos.isEmpty {
                                    photos[0].isCover = true
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(.white, Color.black.opacity(0.6))
                            }
                            .offset(x: 4, y: -4)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var ratingSection: some View {
        VStack(spacing: 10) {
            HStack {
                Text("整体满意度")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Text(String(format: "%.1f / 5.0", overallRating))
                    .font(CoffeeTheme.metricNumber(18))
                    .foregroundStyle(CoffeeTheme.caramel)
            }

            InteractiveStarRating(rating: $overallRating, starSize: 30, spacing: 10)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .coffeeCard(padding: 14, cornerRadius: 16)
    }

    private var quickDrinksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("喝了什么")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Menu {
                    ForEach(CurrencyOption.allCases) { option in
                        Button("\(option.rawValue) (\(option.symbol))") {
                            currencyCode = option.rawValue
                        }
                    }
                } label: {
                    Text("币种 \(CurrencyOption.symbol(for: currencyCode)) ▾")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                }
            }

            // Multi-drink tab pills if user added 2+ drinks
            if drinks.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(drinks.indices, id: \.self) { idx in
                            let selected = idx == activeDrinkIndex
                            HStack(spacing: 4) {
                                Text("第 \(idx + 1) 杯 · \(drinks[idx].brewMethod.displayName)")
                                    .font(.system(size: 12, weight: .semibold))
                                if drinks.count > 1 {
                                    Button {
                                        drinks.remove(at: idx)
                                        activeDrinkIndex = min(activeDrinkIndex, drinks.count - 1)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9, weight: .bold))
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .foregroundStyle(selected ? .white : CoffeeTheme.textPrimary)
                            .background(selected ? CoffeeTheme.roastAccent : CoffeeTheme.surfaceSecondary)
                            .clipShape(Capsule())
                            .onTapGesture { activeDrinkIndex = idx }
                        }
                    }
                }
            }

            // Quick brew method chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(BrewMethod.allCases) { method in
                        let isSelected = drinks[activeDrinkIndex].brewMethod == method
                        SpecialtyChipView(
                            title: method.displayName,
                            sfSymbol: method.sfSymbol,
                            isSelected: isSelected
                        ) {
                            drinks[activeDrinkIndex].brewMethod = method
                            if drinks[activeDrinkIndex].name.isEmpty || BrewMethod.allCases.map(\.displayName).contains(drinks[activeDrinkIndex].name) {
                                drinks[activeDrinkIndex].name = method.displayName
                            }
                        }
                    }
                }
            }

            // Drink name + price + hot/iced
            HStack(spacing: 8) {
                TextField("饮品名称（如：埃塞水洗耶加雪菲）", text: $drinks[activeDrinkIndex].name)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(CoffeeTheme.surfaceSecondary)
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))

                HStack(spacing: 2) {
                    Text(CurrencyOption.symbol(for: currencyCode))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    TextField("价格", text: $drinks[activeDrinkIndex].priceText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .frame(width: 52)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(CoffeeTheme.surfaceSecondary)
                .clipShape(.rect(cornerRadius: 10, style: .continuous))

                Picker("", selection: $drinks[activeDrinkIndex].temperature) {
                    ForEach(DrinkTemperature.allCases) { t in
                        Text(t.displayName).tag(t)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 72)
            }

            Button {
                HapticsManager.shared.lightTap()
                drinks.append(DraftDrink(name: "甜品 / 第二杯", brewMethod: .latte, priceText: "36"))
                activeDrinkIndex = drinks.count - 1
            } label: {
                Label("再记一杯或甜品", systemImage: "plus.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.roastAccent)
            }
        }
        .coffeeCard(padding: 14, cornerRadius: 16)
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("一句话随记")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(CoffeeTheme.textPrimary)
            TextField("记录入口风味、窗边光线或此刻心情...", text: $notes, axis: .vertical)
                .lineLimit(3...6)
                .font(.system(size: 14))
                .padding(12)
                .background(CoffeeTheme.surfaceSecondary)
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
        }
        .coffeeCard(padding: 14, cornerRadius: 16)
    }

    private var quickSpotTagSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("顺手给门店补充标签")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(CoffeeTheme.textSecondary)
            FlowLayout(spacing: 8) {
                ForEach(quickTagCandidates, id: \.key) { item in
                    let isSelected = quickTagKeys.contains(item.key)
                    SpecialtyChipView(title: item.title, sfSymbol: item.symbol, isSelected: isSelected) {
                        if isSelected { quickTagKeys.remove(item.key) } else { quickTagKeys.insert(item.key) }
                    }
                }
            }
        }
    }

    private var deepTastingDrawer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                HapticsManager.shared.softTap()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.84)) {
                    isDeepDrawerExpanded.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: "leaf.circle.fill")
                        .foregroundStyle(CoffeeTheme.roastAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("深度品鉴档案（豆单 · 烘焙度 · SCA 风味轮）")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                        Text(selectedFlavorSummary)
                            .font(.system(size: 11))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: isDeepDrawerExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
            }
            .buttonStyle(.plain)

            if isDeepDrawerExpanded {
                Divider().overlay(CoffeeTheme.borderSubtle.opacity(0.6))

                // Bean origin / variety / process
                VStack(alignment: .leading, spacing: 8) {
                    Text("咖啡豆档案（当前：第 \(activeDrinkIndex + 1) 杯）")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    HStack(spacing: 8) {
                        TextField("产区（如：埃塞·耶加）", text: $drinks[activeDrinkIndex].beanOrigin)
                            .font(.system(size: 13))
                            .padding(9)
                            .background(CoffeeTheme.surfaceSecondary)
                            .clipShape(.rect(cornerRadius: 9, style: .continuous))
                        TextField("处理法（水洗/日晒/蜜处理）", text: $drinks[activeDrinkIndex].processMethod)
                            .font(.system(size: 13))
                            .padding(9)
                            .background(CoffeeTheme.surfaceSecondary)
                            .clipShape(.rect(cornerRadius: 9, style: .continuous))
                    }
                    TextField("豆种（选填，如：瑰夏 / SL28 / 铁皮卡）", text: $drinks[activeDrinkIndex].beanVariety)
                        .font(.system(size: 13))
                        .padding(9)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(.rect(cornerRadius: 9, style: .continuous))
                }

                // 5-Step Roast Picker
                VStack(alignment: .leading, spacing: 6) {
                    Text("烘焙度（影响玻璃豆罐中掉落的豆子色泽）")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    RoastLevelPicker(roastLevel: $drinks[activeDrinkIndex].roastLevel)
                }

                // 7-Family SCA Flavor Chip Selector
                VStack(alignment: .leading, spacing: 10) {
                    Text("SCA 风味标签")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(FlavorFamily.allCases) { family in
                                let isCurrent = selectedFlavorFamily == family
                                Button {
                                    HapticsManager.shared.selection()
                                    selectedFlavorFamily = family
                                } label: {
                                    Text(family.title)
                                        .font(.system(size: 12, weight: isCurrent ? .bold : .medium))
                                        .foregroundStyle(isCurrent ? .white : family.color)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isCurrent ? family.color : family.color.opacity(0.12))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    FlowLayout(spacing: 8) {
                        ForEach(FlavorCatalog.notes(for: selectedFlavorFamily)) { note in
                            let isPicked = drinks[activeDrinkIndex].flavorKeys.contains(note.key)
                            FlavorChipView(flavor: note, isSelected: isPicked) {
                                if isPicked {
                                    drinks[activeDrinkIndex].flavorKeys.remove(note.key)
                                } else {
                                    drinks[activeDrinkIndex].flavorKeys.insert(note.key)
                                }
                            }
                        }
                    }
                }

                // Optional 4-dimension sub-ratings
                Toggle("记录多维度细项评分（风味 / 氛围 / 办公 / 服务）", isOn: $includeSubRatings)
                    .font(.system(size: 13, weight: .medium))
                    .tint(CoffeeTheme.roastAccent)

                if includeSubRatings {
                    VStack(spacing: 8) {
                        subRatingRow(title: "风味表现", value: $flavorRating)
                        subRatingRow(title: "空间氛围", value: $ambianceRating)
                        subRatingRow(title: "办公友好", value: $workFriendlyRating)
                        subRatingRow(title: "出杯服务", value: $serviceRating)
                    }
                }
            }
        }
        .coffeeCard(padding: 14, cornerRadius: 16)
    }

    private func subRatingRow(title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(CoffeeTheme.textSecondary)
                .frame(width: 68, alignment: .leading)
            Slider(value: value, in: 1...5, step: 0.5)
                .tint(CoffeeTheme.caramel)
            Text(String(format: "%.1f", value.wrappedValue))
                .font(.system(size: 13, weight: .bold).monospacedDigit())
                .foregroundStyle(CoffeeTheme.textPrimary)
                .frame(width: 30, alignment: .trailing)
        }
    }

    private var selectedFlavorSummary: String {
        let keys = drinks.flatMap(\.flavorKeys)
        if keys.isEmpty { return "选填 · 展开记录产地处理法与风味词" }
        let names = keys.compactMap { FlavorCatalog.note(for: $0)?.displayName }
        return "已选：\(names.prefix(4).joined(separator: " / "))"
    }

    // MARK: - Initialization & EXIF Loading

    private func bootstrapInitialState() {
        focusDurationSeconds = launchContext.focusDurationSeconds
        if customNewSpotCity.isEmpty {
            customNewSpotCity = locationManager.currentCity
        }
        currencyCode = locationManager.defaultCurrencyCode

        if let record = launchContext.editingRecord {
            selectedSpot = record.spot
            visitedAt = record.visitedAt
            overallRating = record.overallRating
            currencyCode = record.currencyCode
            notes = record.notes
            focusDurationSeconds = record.focusDurationSeconds
            if let f = record.flavorRating {
                includeSubRatings = true
                flavorRating = f
                ambianceRating = record.ambianceRating ?? 4.5
                workFriendlyRating = record.workFriendlyRating ?? 4.0
                serviceRating = record.serviceRating ?? 4.5
            }
            let mappedDrinks = record.sortedDrinks.map { d in
                DraftDrink(
                    name: d.name,
                    brewMethod: d.brewMethod,
                    priceText: d.price.map { String(Int($0)) } ?? "",
                    temperature: d.temperature,
                    beanOrigin: d.beanOrigin,
                    beanVariety: d.beanVariety,
                    processMethod: d.processMethod,
                    roastLevel: d.roastLevel,
                    flavorKeys: Set(d.flavorKeys)
                )
            }
            if !mappedDrinks.isEmpty { drinks = mappedDrinks }
            photos = record.sortedPhotos.compactMap { p in
                guard let full = p.imageData ?? p.thumbnailData else { return nil }
                return DraftPhoto(
                    fullData: full,
                    thumbnailData: p.thumbnailData ?? full,
                    isCover: p.isCover,
                    capturedAt: p.capturedAt,
                    exifLat: p.exifLatitude,
                    exifLon: p.exifLongitude
                )
            }
        } else if let pre = launchContext.preselectedSpot {
            selectedSpot = pre
            currencyCode = pre.currencyCode
            quickTagKeys = pre.tagKeys
        } else if let userLoc = locationManager.currentLocation {
            // Auto-suggest nearest known spot within 150m, else first spot
            let nearest = allSpots.min { a, b in
                userLoc.distance(from: CLLocation(latitude: a.latitude, longitude: a.longitude)) <
                userLoc.distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
            }
            selectedSpot = nearest
            if let nearest {
                currencyCode = nearest.currencyCode
                quickTagKeys = nearest.tagKeys
            }
        } else {
            selectedSpot = allSpots.first
            if let first = selectedSpot {
                currencyCode = first.currencyCode
                quickTagKeys = first.tagKeys
            }
        }
    }

    private func loadPickedPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        var newlyAdded: [DraftPhoto] = []

        for item in items {
            if let raw = try? await item.loadTransferable(type: Data.self),
               let processed = ImageProcessingService.processRawImageData(raw) {
                let isFirst = photos.isEmpty && newlyAdded.isEmpty
                let draft = DraftPhoto(
                    fullData: processed.fullData,
                    thumbnailData: processed.thumbnailData,
                    isCover: isFirst,
                    capturedAt: processed.metadata.capturedAt,
                    exifLat: processed.metadata.mapKitAlignedCoordinate?.latitude,
                    exifLon: processed.metadata.mapKitAlignedCoordinate?.longitude
                )
                newlyAdded.append(draft)

                // Trigger EXIF smart suggestion for the first picked photo
                if isFirst {
                    evaluateEXIFSuggestion(from: processed.metadata)
                }
            }
        }

        photos.append(contentsOf: newlyAdded)
        pickerItems = []
    }

    private func evaluateEXIFSuggestion(from meta: ExtractedPhotoMetadata) {
        var matchedSpot: CafeSpot?
        if let aligned = meta.mapKitAlignedCoordinate {
            let photoLoc = CLLocation(latitude: aligned.latitude, longitude: aligned.longitude)
            let closest = allSpots
                .map { ($0, photoLoc.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))) }
                .filter { $0.1 < 180 }
                .min { $0.1 < $1.1 }
            matchedSpot = closest?.0
        }

        let significantTimeDiff: Bool = {
            guard let captured = meta.capturedAt else { return false }
            return abs(captured.timeIntervalSince(visitedAt)) > 7200
        }()

        guard significantTimeDiff || (matchedSpot != nil && matchedSpot?.id != selectedSpot?.id) else {
            return
        }

        var parts: [String] = []
        if let d = meta.capturedAt {
            parts.append("拍于 \(d.formatted(date: .abbreviated, time: .shortened))")
        }
        if let s = matchedSpot {
            parts.append("位于 \(s.name) 附近")
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            exifSuggestion = EXIFSuggestion(
                date: meta.capturedAt,
                matchedSpot: matchedSpot,
                description: "识别到照片\(parts.joined(separator: "，"))，是否自动填充？"
            )
        }
    }

    // MARK: - Persistence

    private func saveCheckIn() {
        // Resolve or create CafeSpot
        let targetSpot: CafeSpot
        if isCreatingCustomSpot {
            let coord = locationManager.currentLocation?.coordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
            let resolvedCity = customNewSpotCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? locationManager.currentCity
                : customNewSpotCity.trimmingCharacters(in: .whitespacesAndNewlines)
            let created = CafeSpot(
                name: customNewSpotName.trimmingCharacters(in: .whitespacesAndNewlines),
                localizedAddress: resolvedCity,
                city: resolvedCity,
                district: locationManager.currentDistrict,
                countryCode: locationManager.currentCountryCode,
                latitude: coord.latitude,
                longitude: coord.longitude,
                userStatus: .visited,
                currencyCode: currencyCode
            )
            context.insert(created)
            targetSpot = created
        } else if let existing = selectedSpot {
            targetSpot = existing
        } else {
            return
        }

        // Sync quick tags onto target spot
        let tagLookup = Dictionary(uniqueKeysWithValues: allTags.map { ($0.key, $0) })
        var currentTags = targetSpot.tags ?? []
        let currentKeys = Set(currentTags.map(\.key))
        for key in quickTagKeys where !currentKeys.contains(key) {
            if let tag = tagLookup[key] {
                currentTags.append(tag)
            }
        }
        targetSpot.tags = currentTags
        targetSpot.userStatus = .visited
        targetSpot.updatedAt = Date()

        let totalPrice = drinks.reduce(0.0) { $0 + (Double($1.priceText) ?? 0.0) }

        let record: CheckInRecord
        if let editing = launchContext.editingRecord {
            record = editing
            record.spot = targetSpot
            record.visitedAt = visitedAt
            record.overallRating = overallRating
            record.notes = notes
            record.totalCost = totalPrice
            record.currencyCode = currencyCode
            record.focusDurationSeconds = focusDurationSeconds
            record.updatedAt = Date()
            if includeSubRatings {
                record.flavorRating = flavorRating
                record.ambianceRating = ambianceRating
                record.workFriendlyRating = workFriendlyRating
                record.serviceRating = serviceRating
            }
            // Rebuild drinks & photos cleanly
            (record.drinks ?? []).forEach { context.delete($0) }
            (record.photos ?? []).forEach { context.delete($0) }
        } else {
            record = CheckInRecord(
                spot: targetSpot,
                visitedAt: visitedAt,
                overallRating: overallRating,
                flavorRating: includeSubRatings ? flavorRating : nil,
                ambianceRating: includeSubRatings ? ambianceRating : nil,
                workFriendlyRating: includeSubRatings ? workFriendlyRating : nil,
                serviceRating: includeSubRatings ? serviceRating : nil,
                notes: notes,
                totalCost: totalPrice,
                currencyCode: currencyCode,
                focusDurationSeconds: focusDurationSeconds,
                linkedCitywalkStopId: launchContext.linkedCitywalkStopID
            )
            context.insert(record)
        }

        for (idx, d) in drinks.enumerated() {
            let entry = DrinkEntry(
                checkIn: record,
                sortOrder: idx,
                name: d.name.trimmingCharacters(in: .whitespaces).isEmpty ? d.brewMethod.displayName : d.name,
                brewMethod: d.brewMethod,
                price: Double(d.priceText),
                temperature: d.temperature,
                beanOrigin: d.beanOrigin,
                beanVariety: d.beanVariety,
                processMethod: d.processMethod,
                roastLevel: d.roastLevel,
                flavorKeys: Array(d.flavorKeys)
            )
            context.insert(entry)
        }

        for (idx, p) in photos.enumerated() {
            let photo = CheckInPhoto(
                checkIn: record,
                sortOrder: idx,
                isCover: p.isCover,
                imageData: p.fullData,
                thumbnailData: p.thumbnailData,
                capturedAt: p.capturedAt,
                exifLatitude: p.exifLat,
                exifLongitude: p.exifLon
            )
            context.insert(photo)
        }

        ThumbnailCache.shared.invalidate(forKey: targetSpot.id.uuidString)
        try? context.save()

        let refreshedCheckIns = (try? context.fetch(FetchDescriptor<CheckInRecord>())) ?? allCheckIns
        let refreshedSpots = (try? context.fetch(FetchDescriptor<CafeSpot>())) ?? allSpots
        appState.notifyCheckInSaved(
            record,
            spots: refreshedSpots,
            checkIns: refreshedCheckIns,
            routes: allRoutes,
            context: context
        )
        dismiss()
    }
}

// MARK: - Spot Selector Sub-Sheet (Saved Spots + Live Apple MapKit Nearby Search)
private struct SpotSelectorSheet: View {
    let spots: [CafeSpot]
    let locationManager: LocationManager
    @Binding var selectedSpot: CafeSpot?
    @Binding var isCreatingCustom: Bool

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var nearbyDiscovered: [DiscoveredCafe] = []
    @State private var isSearchingNearby = false

    private var filteredSaved: [CafeSpot] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return spots }
        return spots.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.city.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        isCreatingCustom = true
                        dismiss()
                    } label: {
                        Label("新建未收录门店（快闪店 / 独立新店）", systemImage: "plus.circle.fill")
                            .foregroundStyle(CoffeeTheme.roastAccent)
                            .fontWeight(.semibold)
                    }
                }

                // Live nearby MapKit cafes around user's real current location
                Section {
                    if isSearchingNearby {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在搜索周边真实咖啡馆...")
                                .font(.system(size: 13))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                    } else if nearbyDiscovered.isEmpty {
                        Text(locationManager.currentLocation == nil
                             ? "开启定位或输入店名即可实时搜索附近咖啡馆"
                             : "输入店名关键词可搜索任意咖啡馆")
                            .font(.system(size: 13))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    } else {
                        ForEach(nearbyDiscovered) { cafe in
                            Button {
                                let spot = promoteOrReuseSpot(from: cafe)
                                selectedSpot = spot
                                isCreatingCustom = false
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cafe.name)
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                            .fontWeight(.medium)
                                        Text(cafe.address.isEmpty ? "\(cafe.city) \(cafe.district)" : cafe.address)
                                            .font(.caption)
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if let dist = locationManager.formattedDistanceAndWalk(to: cafe.coordinate) {
                                        Text(dist)
                                            .font(.caption2)
                                            .foregroundStyle(CoffeeTheme.roastAccent)
                                    }
                                }
                            }
                        }
                    }
                } header: {
                    Text(search.trimmingCharacters(in: .whitespaces).isEmpty
                         ? "附近真实咖啡馆（\(locationManager.currentCityDisplayName)）"
                         : "Apple 地图搜索结果")
                }

                if !filteredSaved.isEmpty {
                    Section("已收藏 / 打卡过的门店（\(filteredSaved.count)）") {
                        ForEach(filteredSaved) { spot in
                            Button {
                                selectedSpot = spot
                                isCreatingCustom = false
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(spot.name)
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                            .fontWeight(.medium)
                                        Text(spot.regionSummary)
                                            .font(.caption)
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                    }
                                    Spacer()
                                    if selectedSpot?.id == spot.id {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(CoffeeTheme.roastAccent)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "输入咖啡馆名实时搜索")
            .onSubmit(of: .search) {
                Task { await runLiveSearch() }
            }
            .task {
                await runLiveSearch()
            }
            .navigationTitle("选择门店")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func runLiveSearch() async {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let loc = locationManager.currentLocation else {
            guard !query.isEmpty else { return }
            isSearchingNearby = true
            let worldRegion = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 35.0, longitude: 105.0),
                span: MKCoordinateSpan(latitudeDelta: 30, longitudeDelta: 30)
            )
            nearbyDiscovered = await MapSearchService.searchCafes(in: worldRegion, query: query)
            isSearchingNearby = false
            return
        }

        isSearchingNearby = true
        let spanDelta = query.isEmpty ? 0.025 : 0.15
        let region = MKCoordinateRegion(
            center: loc.coordinate,
            span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta)
        )
        nearbyDiscovered = await MapSearchService.searchCafes(in: region, query: query)
        isSearchingNearby = false
    }

    private func promoteOrReuseSpot(from cafe: DiscoveredCafe) -> CafeSpot {
        // Deduplicate against already-saved CafeSpots
        let savedNodes = spots.map { MapCafeNode.from(spot: $0) }
        if let existingNode = savedNodes.first(where: { MapAnnotationMerger.isDuplicate(existing: $0, candidate: cafe) }),
           let existingSpot = spots.first(where: { $0.id == existingNode.id }) {
            return existingSpot
        }

        let created = CafeSpot(
            id: cafe.id,
            mapItemIdentifier: cafe.mapItemIdentifier,
            name: cafe.name,
            localizedAddress: cafe.address,
            city: cafe.city.isEmpty ? locationManager.currentCity : cafe.city,
            district: cafe.district.isEmpty ? locationManager.currentDistrict : cafe.district,
            countryCode: cafe.countryCode,
            latitude: cafe.latitude,
            longitude: cafe.longitude,
            coordinateSource: .appleMapKit,
            userStatus: .none,
            businessStatus: .active,
            currencyCode: locationManager.defaultCurrencyCode
        )
        created.phoneNumber = cafe.phoneNumber
        created.websiteURL = cafe.websiteURL
        context.insert(created)
        try? context.save()
        return created
    }
}
