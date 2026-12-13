import MapKit
import SwiftData
import SwiftUI

struct CafeDetailSheet: View {
    @Bindable var spot: CafeSpot
    let locationManager: LocationManager

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    @Query(sort: \CafeTag.displayName) private var allTags: [CafeTag]
    @Query(sort: \CafeList.sortOrder) private var customLists: [CafeList]

    @State private var lookAroundScene: MKLookAroundScene?
    @State private var mapSnapshotImage: UIImage?
    @State private var isShowingNavPicker = false
    @State private var isShowingTagPicker = false
    @State private var isShowingListPicker = false
    @State private var isEditingNote = false
    @State private var draftNote: String = ""
    @State private var selectedCheckInForDetail: CheckInRecord?
    @State private var copiedAddressToast = false

    private var allPhotos: [CheckInPhoto] {
        spot.sortedCheckIns.flatMap(\.sortedPhotos)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    heroHeader

                    VStack(alignment: .leading, spacing: 16) {
                        titleAndMetaSection
                        actionButtonRow
                        cafeFocusEntryCard
                        tagsSection
                        addressAndLookAroundSection
                        visitHistorySection
                        privateNoteAndStatusSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
            .background(CoffeeTheme.canvas)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        HapticsManager.shared.selection()
                        spot.isFavorite.toggle()
                        spot.updatedAt = Date()
                        try? context.save()
                    } label: {
                        Image(systemName: spot.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(spot.isFavorite ? CoffeeTheme.caramel : CoffeeTheme.textPrimary)
                    }
                    .accessibilityLabel(spot.isFavorite ? "取消私藏宝藏" : "设为私藏宝藏")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if let latest = spot.sortedCheckIns.first {
                            Button {
                                HapticsManager.shared.lightTap()
                                dismiss()
                                appState.shareTarget = .checkIn(latest)
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .foregroundStyle(CoffeeTheme.textPrimary)
                            }
                        }

                        Button("关闭") { dismiss() }
                            .fontWeight(.medium)
                    }
                }
            }
            .confirmationDialog("选择导航方式", isPresented: $isShowingNavPicker, titleVisibility: .visible) {
                ForEach(ExternalNavigationService.availableApps()) { app in
                    Button(app.title) {
                        ExternalNavigationService.openNavigation(
                            to: spot.name,
                            coordinate: spot.coordinate,
                            coordinateSource: spot.coordinateSource,
                            via: app
                        )
                    }
                }
                Button("复制门店地址") {
                    UIPasteboard.general.string = spot.localizedAddress
                    copiedAddressToast = true
                    HapticsManager.shared.success()
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $isShowingTagPicker) {
                InlineTagPickerSheet(spot: spot, allTags: allTags)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $isShowingListPicker) {
                AddToListSheet(spot: spot, lists: customLists)
                    .presentationDetents([.medium])
            }
            .sheet(item: $selectedCheckInForDetail) { record in
                CheckInDetailView(record: record)
            }
            .task(id: spot.id) {
                draftNote = spot.personalNote
                await loadLookAroundAndSnapshot()
            }
            .overlay(alignment: .top) {
                if copiedAddressToast {
                    Text("已复制地址到剪贴板")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(CoffeeTheme.roastAccent)
                        .clipShape(Capsule())
                        .padding(.top, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .task {
                            try? await Task.sleep(for: .seconds(1.8))
                            withAnimation { copiedAddressToast = false }
                        }
                }
            }
        }
    }

    // MARK: - Sections

    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            if !allPhotos.isEmpty {
                TabView {
                    ForEach(allPhotos) { photo in
                        if let data = photo.imageData ?? photo.thumbnailData,
                           let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 230)
                                .clipped()
                        }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: allPhotos.count > 1 ? .automatic : .never))
                .frame(height: 230)
            } else if let snapshot = mapSnapshotImage {
                Image(uiImage: snapshot)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 195)
                    .clipped()
                    .overlay(
                        LinearGradient(
                            colors: [.clear, CoffeeTheme.canvas.opacity(0.65)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                    )
            } else {
                ZStack {
                    LinearGradient(
                        colors: [CoffeeTheme.surfaceSecondary, CoffeeTheme.roastAccent.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    VStack(spacing: 8) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                        Text(spot.regionSummary)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                }
                .frame(height: 185)
            }

            if spot.businessStatus == .permanentlyClosed {
                HStack(spacing: 6) {
                    Image(systemName: "archivebox.fill")
                    Text("已歇业 · 永久保留你的 \(spot.visitCount) 次美好记忆")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(CoffeeTheme.closedRed.opacity(0.9))
                .clipShape(Capsule())
                .padding(14)
            }
        }
    }

    private var titleAndMetaSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(spot.name)
                    .font(CoffeeTheme.editorialTitle(24))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer(minLength: 8)
                if let rating = spot.averageRating {
                    VStack(alignment: .trailing, spacing: 2) {
                        ScoreBadgePill(score: rating)
                        Text("\(spot.visitCount) 次打卡")
                            .font(.system(size: 11))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(spot.isOpenNow ? CoffeeTheme.openGreen : CoffeeTheme.closedRed)
                        .frame(width: 7, height: 7)
                    Text(spot.isOpenNow ? "营业中 \(spot.openingHoursText)" : "休息中 · \(spot.openingHoursText)")
                        .foregroundStyle(spot.isOpenNow ? CoffeeTheme.openGreen : CoffeeTheme.closedRed)
                }

                if let dist = locationManager.formattedDistanceAndWalk(to: spot.coordinate) {
                    Text("· \(dist)")
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }

                if spot.estimatedAvgPrice > 0 {
                    Text("· 人均 \(CurrencyOption.symbol(for: spot.currencyCode))\(Int(spot.estimatedAvgPrice))")
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
            }
            .font(.system(size: 12, weight: .medium))
        }
    }

    private var actionButtonRow: some View {
        HStack(spacing: 10) {
            Button {
                HapticsManager.shared.mediumTap()
                dismiss()
                appState.checkInContext = CheckInLaunchContext(preselectedSpot: spot)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 16, weight: .semibold))
                    Text("打卡")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(CoffeeTheme.roastAccent)
                .clipShape(.rect(cornerRadius: 14, style: .continuous))
            }

            Button {
                HapticsManager.shared.lightTap()
                if spot.userStatus == .wishlist {
                    spot.userStatus = spot.visitCount > 0 ? .visited : .none
                } else {
                    spot.userStatus = .wishlist
                }
                spot.updatedAt = Date()
                try? context.save()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: spot.userStatus == .wishlist ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 16, weight: .semibold))
                    Text(spot.userStatus == .wishlist ? "已想去" : "想去")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(spot.userStatus == .wishlist ? CoffeeTheme.caramel : CoffeeTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(CoffeeTheme.surface)
                .clipShape(.rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.7))
            }

            Button {
                HapticsManager.shared.lightTap()
                isShowingListPicker = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 16, weight: .semibold))
                    Text("清单")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(CoffeeTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(CoffeeTheme.surface)
                .clipShape(.rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.7))
            }

            Button {
                HapticsManager.shared.lightTap()
                isShowingNavPicker = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "location.north.line.fill")
                        .font(.system(size: 16, weight: .semibold))
                    Text("导航")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(CoffeeTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(CoffeeTheme.surface)
                .clipShape(.rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.7))
            }
        }
        .buttonStyle(.plain)
    }

    private var cafeFocusEntryCard: some View {
        Button {
            HapticsManager.shared.mediumTap()
            dismiss()
            appState.focusSpot = spot
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(CoffeeTheme.roastAccent.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Image(systemName: "timer")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("开启在店沉浸专注（Cafe Focus）")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                    Text("极简圆环计时与轻柔白噪音，结束一键落豆打卡")
                        .font(.system(size: 11))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.textSecondary)
            }
            .coffeeCard(padding: 12, cornerRadius: 16)
        }
        .buttonStyle(.plain)
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("咖啡属性标签")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Button {
                    HapticsManager.shared.lightTap()
                    isShowingTagPicker = true
                } label: {
                    Label("编辑标签", systemImage: "plus.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                }
            }

            if spot.sortedTags.isEmpty {
                Button {
                    isShowingTagPicker = true
                } label: {
                    Text("还没有为这家店打标 · 点此 1 秒标记手冲 / 插座 / 宠物友好")
                        .font(.system(size: 12))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(spot.sortedTags) { tag in
                        SpecialtyChipView(title: tag.displayName, sfSymbol: tag.sfSymbol, isSelected: false)
                    }
                    SpecialtyChipView(title: "+ 补标", isSelected: false) {
                        isShowingTagPicker = true
                    }
                }
            }
        }
    }

    private var addressAndLookAroundSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("位置与街景")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(CoffeeTheme.textPrimary)

            HStack {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(CoffeeTheme.roastAccent)
                Text(spot.localizedAddress.isEmpty ? spot.regionSummary : spot.localizedAddress)
                    .font(.system(size: 13))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Button("复制") {
                    UIPasteboard.general.string = spot.localizedAddress
                    withAnimation { copiedAddressToast = true }
                    HapticsManager.shared.lightTap()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CoffeeTheme.roastAccent)
            }
            .coffeeCard(padding: 12, cornerRadius: 14)

            if let lookAroundScene {
                LookAroundPreview(initialScene: lookAroundScene)
                    .frame(height: 150)
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.7)
                    )
            }
        }
    }

    private var visitHistorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("我的打卡记录（\(spot.visitCount)）")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
            }

            if spot.sortedCheckIns.isEmpty {
                Text("还没有在这里留过足迹，喝完第一杯记得来点亮照片气泡。")
                    .font(.system(size: 13))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CoffeeTheme.surface)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
            } else {
                VStack(spacing: 10) {
                    ForEach(spot.sortedCheckIns) { record in
                        Button {
                            selectedCheckInForDetail = record
                        } label: {
                            HStack(spacing: 12) {
                                if let thumb = record.coverPhoto?.thumbnailData ?? record.coverPhoto?.imageData,
                                   let img = UIImage(data: thumb) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 58, height: 58)
                                        .clipShape(.rect(cornerRadius: 11, style: .continuous))
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(record.primaryDrink?.name ?? "探店打卡")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        ScoreBadgePill(score: record.overallRating, compact: true)
                                    }
                                    if !record.notes.isEmpty {
                                        Text(record.notes)
                                            .font(.system(size: 12))
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                            .lineLimit(2)
                                    }
                                    Text(record.visitedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.system(size: 11))
                                        .foregroundStyle(CoffeeTheme.textSecondary.opacity(0.85))
                                }
                            }
                            .coffeeCard(padding: 12, cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var privateNoteAndStatusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("私密备注")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Spacer()
                Button(isEditingNote ? "保存备注" : "编辑") {
                    if isEditingNote {
                        spot.personalNote = draftNote
                        spot.updatedAt = Date()
                        try? context.save()
                        HapticsManager.shared.success()
                    }
                    isEditingNote.toggle()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CoffeeTheme.roastAccent)
            }

            if isEditingNote {
                TextField("记录点单秘籍、最佳窗边位或避雷提醒...", text: $draftNote, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.system(size: 14))
                    .padding(12)
                    .background(CoffeeTheme.surface)
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(CoffeeTheme.roastAccent, lineWidth: 1))
            } else {
                Text(spot.personalNote.isEmpty ? "暂无备注，点右上角记录你的私藏攻略。" : spot.personalNote)
                    .font(.system(size: 13))
                    .foregroundStyle(spot.personalNote.isEmpty ? CoffeeTheme.textSecondary : CoffeeTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .coffeeCard(padding: 12, cornerRadius: 14)
            }

            // Soft business status control (preserves visit memory even when closed)
            HStack {
                Text("门店营业状态")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                Spacer()
                Menu {
                    ForEach(CafeBusinessStatus.allCases, id: \.rawValue) { status in
                        Button(status.displayName) {
                            spot.businessStatus = status
                            spot.updatedAt = Date()
                            try? context.save()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(spot.businessStatus.displayName)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10))
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(spot.businessStatus == .active ? CoffeeTheme.openGreen : CoffeeTheme.closedRed)
                }
            }
            .padding(.top, 6)
        }
    }

    private func loadLookAroundAndSnapshot() async {
        // 1. Probe Apple Look Around silently
        let request = MKLookAroundSceneRequest(coordinate: spot.coordinate)
        if let scene = try? await request.scene {
            lookAroundScene = scene
        }

        // 2. Render muted vector neighborhood snapshot if spot has no photos yet
        if allPhotos.isEmpty {
            let options = MKMapSnapshotter.Options()
            options.region = MKCoordinateRegion(
                center: spot.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.0045, longitudeDelta: 0.0045)
            )
            options.size = CGSize(width: 420, height: 220)
            options.pointOfInterestFilter = .excludingAll
            let snapshotter = MKMapSnapshotter(options: options)
            if let shot = try? await snapshotter.start() {
                mapSnapshotImage = shot.image
            }
        }
    }
}

// MARK: - Inline Tag Picker Sheet
private struct InlineTagPickerSheet: View {
    @Bindable var spot: CafeSpot
    let allTags: [CafeTag]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var customTagName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Add custom personal tag
                    HStack {
                        TextField("新建自定义标签（如：好停车、拉花绝美）", text: $customTagName)
                            .font(.system(size: 14))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(CoffeeTheme.surfaceSecondary)
                            .clipShape(Capsule())
                        Button("添加") {
                            let trimmed = customTagName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let key = "custom.\(UUID().uuidString.prefix(8))"
                            let tag = CafeTag(key: key, displayName: trimmed, category: .custom, sfSymbol: "tag.fill", isBuiltIn: false)
                            context.insert(tag)
                            var current = spot.tags ?? []
                            current.append(tag)
                            spot.tags = current
                            try? context.save()
                            customTagName = ""
                            HapticsManager.shared.success()
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                    }

                    ForEach(CafeTagCategory.allCases) { category in
                        let tags = allTags.filter { $0.category == category }
                        if !tags.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(category.title)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                FlowLayout(spacing: 8) {
                                    ForEach(tags) { tag in
                                        let isAssigned = (spot.tags ?? []).contains(where: { $0.id == tag.id })
                                        SpecialtyChipView(
                                            title: tag.displayName,
                                            sfSymbol: tag.sfSymbol,
                                            isSelected: isAssigned
                                        ) {
                                            toggle(tag)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle("标记咖啡属性")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func toggle(_ tag: CafeTag) {
        var current = spot.tags ?? []
        if let idx = current.firstIndex(where: { $0.id == tag.id }) {
            current.remove(at: idx)
        } else {
            current.append(tag)
        }
        spot.tags = current
        spot.updatedAt = Date()
        try? context.save()
    }
}

// MARK: - Add To Custom List Sheet
private struct AddToListSheet: View {
    let spot: CafeSpot
    let lists: [CafeList]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var newListTitle = ""

    var body: some View {
        NavigationStack {
            List {
                Section("新建主题清单") {
                    HStack {
                        TextField("输入清单名称（如：东京手冲朝圣）", text: $newListTitle)
                        Button("创建并加入") {
                            let trimmed = newListTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let list = CafeList(title: trimmed, sortOrder: lists.count)
                            context.insert(list)
                            let item = CafeListItem(list: list, spot: spot, sortOrder: 0)
                            context.insert(item)
                            try? context.save()
                            newListTitle = ""
                            HapticsManager.shared.success()
                        }
                        .disabled(newListTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section("加入已有清单") {
                    if lists.isEmpty {
                        Text("还没有自定义主题清单")
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    } else {
                        ForEach(lists) { list in
                            let alreadyIn = list.sortedItems.contains { $0.spot?.id == spot.id }
                            Button {
                                HapticsManager.shared.selection()
                                if alreadyIn {
                                    for item in list.sortedItems where item.spot?.id == spot.id {
                                        context.delete(item)
                                    }
                                } else {
                                    let item = CafeListItem(list: list, spot: spot, sortOrder: list.sortedItems.count)
                                    context.insert(item)
                                }
                                try? context.save()
                            } label: {
                                HStack {
                                    Image(systemName: list.iconName)
                                        .foregroundStyle(Color(hexString: list.accentHex))
                                    VStack(alignment: .leading) {
                                        Text(list.title)
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                        Text("\(list.sortedItems.count) 家门店")
                                            .font(.caption)
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: alreadyIn ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(alreadyIn ? CoffeeTheme.roastAccent : CoffeeTheme.borderSubtle)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("加入咖啡清单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
