import SwiftData
import SwiftUI

struct CheckInDetailView: View {
    let record: CheckInRecord

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !record.sortedPhotos.isEmpty {
                        TabView {
                            ForEach(record.sortedPhotos) { photo in
                                if let data = photo.imageData ?? photo.thumbnailData,
                                   let img = UIImage(data: data) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(height: 310)
                                        .clipped()
                                }
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: record.sortedPhotos.count > 1 ? .automatic : .never))
                        .frame(height: 310)
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        // Header
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.spot?.name ?? "咖啡馆记忆")
                                    .font(CoffeeTheme.editorialTitle(24))
                                    .foregroundStyle(CoffeeTheme.textPrimary)
                                Text("\(record.spot?.regionSummary ?? "") · \(record.visitedAt.formatted(date: .long, time: .shortened))")
                                    .font(.system(size: 12))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                            }
                            Spacer()
                            ScoreBadgePill(score: record.overallRating)
                        }

                        // Prominent Share Studio CTA
                        Button {
                            HapticsManager.shared.mediumTap()
                            dismiss()
                            appState.shareTarget = .checkIn(record)
                        } label: {
                            HStack {
                                Image(systemName: "wand.and.stars")
                                Text("在 Share Studio 生成探店海报 / 小票")
                                    .font(.system(size: 14, weight: .semibold))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .background(CoffeeTheme.roastAccent)
                            .clipShape(.rect(cornerRadius: 15, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        // Cafe Focus duration badge if recorded
                        if let focus = record.focusDurationSeconds, focus > 0 {
                            HStack(spacing: 8) {
                                Image(systemName: "timer")
                                    .foregroundStyle(CoffeeTheme.roastAccent)
                                Text("在店沉浸专注时光：\(focus / 60) 分钟")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(CoffeeTheme.textPrimary)
                            }
                            .coffeeCard(padding: 12, cornerRadius: 14)
                        }

                        // Drinks & Bean Profiles
                        ForEach(record.sortedDrinks) { drink in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Label(drink.brewMethod.displayName, systemImage: drink.brewMethod.sfSymbol)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CoffeeTheme.roastAccent)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(CoffeeTheme.surfaceSecondary)
                                        .clipShape(Capsule())

                                    Text(drink.temperature.displayName)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(CoffeeTheme.textSecondary)

                                    Spacer()

                                    if let price = drink.price, price > 0 {
                                        Text("\(CurrencyOption.symbol(for: record.currencyCode))\(Int(price))")
                                            .font(CoffeeTheme.metricNumber(16))
                                            .foregroundStyle(CoffeeTheme.textPrimary)
                                    }
                                }

                                Text(drink.name)
                                    .font(CoffeeTheme.cardTitle(17))
                                    .foregroundStyle(CoffeeTheme.textPrimary)

                                if !drink.beanOrigin.isEmpty || !drink.processMethod.isEmpty || !drink.beanVariety.isEmpty {
                                    HStack(spacing: 12) {
                                        if !drink.beanOrigin.isEmpty {
                                            Label(drink.beanOrigin, systemImage: "globe.asia.australia")
                                        }
                                        if !drink.processMethod.isEmpty {
                                            Label(drink.processMethod, systemImage: "drop.halffull")
                                        }
                                        if !drink.beanVariety.isEmpty {
                                            Label(drink.beanVariety, systemImage: "leaf")
                                        }
                                    }
                                    .font(.system(size: 12))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                }

                                if let roast = drink.roastLevel {
                                    HStack(spacing: 6) {
                                        Text("烘焙度")
                                            .font(.system(size: 12))
                                            .foregroundStyle(CoffeeTheme.textSecondary)
                                        ForEach(1...5, id: \.self) { idx in
                                            Circle()
                                                .fill(idx <= roast ? CoffeeTheme.roastColor(for: roast) : CoffeeTheme.borderSubtle)
                                                .frame(width: 8, height: 8)
                                        }
                                    }
                                }

                                if !drink.flavorNotes.isEmpty {
                                    FlowLayout(spacing: 6) {
                                        ForEach(drink.flavorNotes) { note in
                                            FlavorChipView(flavor: note)
                                        }
                                    }
                                }
                            }
                            .coffeeCard(padding: 14, cornerRadius: 16)
                        }

                        // Journal notes
                        if !record.notes.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("手账随记")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                Text(record.notes)
                                    .font(.system(size: 15))
                                    .lineSpacing(5)
                                    .foregroundStyle(CoffeeTheme.textPrimary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .coffeeCard(padding: 14, cornerRadius: 16)
                        }

                        // Optional 4-dimension scores
                        if let f = record.flavorRating {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("细项品评")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                scoreBar(label: "风味表现", score: f)
                                if let a = record.ambianceRating { scoreBar(label: "空间氛围", score: a) }
                                if let w = record.workFriendlyRating { scoreBar(label: "办公友好", score: w) }
                                if let s = record.serviceRating { scoreBar(label: "出杯服务", score: s) }
                            }
                            .coffeeCard(padding: 14, cornerRadius: 16)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
            .background(CoffeeTheme.canvas)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            dismiss()
                            appState.checkInContext = CheckInLaunchContext(editingRecord: record)
                        } label: {
                            Label("编辑打卡", systemImage: "pencil")
                        }
                        Button {
                            dismiss()
                            appState.shareTarget = .checkIn(record)
                        } label: {
                            Label("生成分享海报", systemImage: "square.and.arrow.up")
                        }
                        Divider()
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("删除记录", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(CoffeeTheme.textPrimary)
                    }
                }
            }
            .confirmationDialog("确定删除这条打卡记忆吗？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    let spot = record.spot
                    context.delete(record)
                    try? context.save()
                    if let spot, spot.visitCount == 0 && spot.userStatus == .visited {
                        spot.userStatus = .none
                        try? context.save()
                    }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func scoreBar(label: String, score: Double) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(CoffeeTheme.textSecondary)
                .frame(width: 56, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(CoffeeTheme.surfaceSecondary)
                    Capsule()
                        .fill(CoffeeTheme.caramel)
                        .frame(width: geo.size.width * CGFloat(score / 5.0))
                }
            }
            .frame(height: 7)
            Text(String(format: "%.1f", score))
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(CoffeeTheme.textPrimary)
                .frame(width: 26, alignment: .trailing)
        }
    }
}
