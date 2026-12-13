import MapKit
import SwiftUI

/// WYSIWYG Share Studio rendering @3x Retina PNG posters via SwiftUI ImageRenderer.
struct ShareStudioSheet: View {
    let target: ShareTarget

    @Environment(\.dismiss) private var dismiss

    @State private var selectedTemplate: SharePosterTemplate = .editorialPoster
    @State private var palette: SharePosterPalette = .oatLight
    @State private var aspect: ShareAspectRatio = .portrait3x4
    @State private var privacy = SharePrivacyOptions()
    @State private var mapSnapshot: UIImage?
    @State private var renderedImage: UIImage?
    @State private var savedToast = false

    private var availableTemplates: [SharePosterTemplate] {
        switch target {
        case .checkIn: [.editorialPoster, .thermalReceipt]
        case .citywalk: [.citywalkLongMap]
        case .monthlyJar: [.monthlyBeanJar]
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Live Poster Preview
                    posterPreview
                        .scaleEffect(aspect == .story9x16 ? 0.68 : 0.85)
                        .frame(height: aspect == .story9x16 ? 445 : (aspect == .square1x1 ? 320 : 415))
                        .frame(maxWidth: .infinity)

                    // Customization Controls
                    VStack(alignment: .leading, spacing: 14) {
                        if availableTemplates.count > 1 {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("版式模板")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                Picker("模板", selection: $selectedTemplate) {
                                    ForEach(availableTemplates) { t in
                                        Text(t.title).tag(t)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("纸媒色调")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                            HStack(spacing: 8) {
                                ForEach(SharePosterPalette.allCases) { p in
                                    SpecialtyChipView(title: p.title, isSelected: palette == p) {
                                        palette = p
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("画幅比例")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                            HStack(spacing: 8) {
                                ForEach(ShareAspectRatio.allCases) { r in
                                    SpecialtyChipView(title: r.title, isSelected: aspect == r) {
                                        aspect = r
                                    }
                                }
                            }
                        }

                        Divider().overlay(CoffeeTheme.borderSubtle.opacity(0.6))

                        VStack(alignment: .leading, spacing: 8) {
                            Text("隐私与细节开关")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                            Toggle("显示消费金额", isOn: $privacy.showPrice)
                            Toggle("显示完整日期与时间", isOn: $privacy.showExactDate)
                            Toggle("显示精准街道门牌", isOn: $privacy.showExactAddress)
                            Toggle("保留底部品牌水印", isOn: $privacy.showWatermark)
                        }
                        .font(.system(size: 13))
                        .tint(CoffeeTheme.roastAccent)
                    }
                    .coffeeCard(padding: 15, cornerRadius: 20)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
            .background(CoffeeTheme.canvas)
            .navigationTitle("Share Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        exportToPhotoLibrary()
                    } label: {
                        Label(savedToast ? "已保存到相册 ✓" : "保存到相册", systemImage: "square.and.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(CoffeeTheme.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.8))
                    }

                    if let renderedImage {
                        ShareLink(
                            item: Image(uiImage: renderedImage),
                            preview: SharePreview("Coffie Map 探店海报", image: Image(uiImage: renderedImage))
                        ) {
                            Label("一键分享", systemImage: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(CoffeeTheme.roastAccent)
                                .clipShape(Capsule())
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
            .onAppear {
                selectedTemplate = availableTemplates.first ?? .editorialPoster
                renderCurrentPoster()
            }
            .task {
                await loadMapSnapshotIfNeeded()
                renderCurrentPoster()
            }
            .onChange(of: selectedTemplate) { _, _ in renderCurrentPoster() }
            .onChange(of: palette) { _, _ in
                Task {
                    await loadMapSnapshotIfNeeded()
                    renderCurrentPoster()
                }
            }
            .onChange(of: aspect) { _, _ in renderCurrentPoster() }
            .onChange(of: privacy) { _, _ in renderCurrentPoster() }
        }
    }

    @ViewBuilder
    private var posterPreview: some View {
        switch target {
        case .checkIn(let record):
            if selectedTemplate == .thermalReceipt {
                ThermalReceiptCardView(record: record, palette: palette, aspect: aspect, privacy: privacy)
            } else {
                EditorialMagazinePosterView(record: record, mapSnapshot: mapSnapshot, palette: palette, aspect: aspect, privacy: privacy)
            }
        case .citywalk(let route):
            CitywalkRoutePosterView(route: route, mapSnapshot: mapSnapshot, palette: palette, aspect: aspect, privacy: privacy)
        case .monthlyJar(let year, let month, let records):
            MonthlyJarPosterView(year: year, month: month, checkIns: records, palette: palette, aspect: aspect, privacy: privacy)
        }
    }

    private func renderCurrentPoster() {
        let renderer = ImageRenderer(content: posterPreview)
        renderer.scale = 3.0
        renderedImage = renderer.uiImage
    }

    private func exportToPhotoLibrary() {
        renderCurrentPoster()
        guard let image = renderedImage else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        HapticsManager.shared.success()
        withAnimation { savedToast = true }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation { savedToast = false }
        }
    }

    private func loadMapSnapshotIfNeeded() async {
        let options = MKMapSnapshotter.Options()
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(userInterfaceStyle: palette == .espressoDark ? .dark : .light)

        switch target {
        case .checkIn(let record):
            guard let spot = record.spot else { return }
            options.region = MKCoordinateRegion(
                center: spot.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
            )
            options.size = CGSize(width: 220, height: 220)
            if let shot = try? await MKMapSnapshotter(options: options).start() {
                mapSnapshot = shot.image
            }

        case .citywalk(let route):
            let coords = route.sortedStops.compactMap { $0.spot?.coordinate }
            guard !coords.isEmpty else { return }
            let lats = coords.map(\.latitude)
            let lons = coords.map(\.longitude)
            let center = CLLocationCoordinate2D(
                latitude: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2,
                longitude: ((lons.min() ?? 0) + (lons.max() ?? 0)) / 2
            )
            let span = MKCoordinateSpan(
                latitudeDelta: max(((lats.max() ?? 0) - (lats.min() ?? 0)) * 1.6, 0.015),
                longitudeDelta: max(((lons.max() ?? 0) - (lons.min() ?? 0)) * 1.6, 0.015)
            )
            options.region = MKCoordinateRegion(center: center, span: span)
            options.size = CGSize(width: 340, height: 240)
            if let shot = try? await MKMapSnapshotter(options: options).start() {
                mapSnapshot = drawStopsOverlay(on: shot, coords: coords)
            }

        case .monthlyJar:
            break
        }
    }

    private func drawStopsOverlay(on snapshot: MKMapSnapshotter.Snapshot, coords: [CLLocationCoordinate2D]) -> UIImage {
        let img = snapshot.image
        let renderer = UIGraphicsImageRenderer(size: img.size)
        return renderer.image { ctx in
            img.draw(at: .zero)
            let cg = ctx.cgContext
            let points = coords.map { snapshot.point(for: $0) }

            // Draw glowing amber route path
            if points.count >= 2 {
                let path = UIBezierPath()
                path.move(to: points[0])
                for pt in points.dropFirst() { path.addLine(to: pt) }
                UIColor(red: 0.83, green: 0.54, blue: 0.23, alpha: 0.95).setStroke()
                path.lineWidth = 3.5
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.stroke()
            }

            // Numbered markers
            for (idx, pt) in points.enumerated() {
                let r: CGFloat = 11
                let circleRect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                UIColor(red: 0.36, green: 0.23, blue: 0.13, alpha: 1).setFill()
                cg.fillEllipse(in: circleRect)
                UIColor.white.setStroke()
                cg.setLineWidth(2)
                cg.strokeEllipse(in: circleRect)

                let text = "\(idx + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 11),
                    .foregroundColor: UIColor.white
                ]
                let tSize = text.size(withAttributes: attrs)
                text.draw(at: CGPoint(x: pt.x - tSize.width / 2, y: pt.y - tSize.height / 2), withAttributes: attrs)
            }
        }
    }
}
