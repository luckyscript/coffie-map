import SpriteKit
import SwiftUI

/// FocusPomo-inspired 3-layer transparent glass jar holding physical, shakeable, tappable coffee beans.
struct BeanJarView: View {
    let monthDate: Date
    let monthCheckIns: [CheckInRecord]
    let dropTrigger: Int
    let onPreviousMonth: () -> Void
    let onNextMonth: () -> Void
    let onOpenCheckIn: (CheckInRecord) -> Void
    let onShareJar: () -> Void

    @State private var scene: BeanJarScene = {
        let s = BeanJarScene(size: CGSize(width: 260, height: 225))
        s.scaleMode = .resizeFill
        return s
    }()
    @State private var selectedRecord: CheckInRecord?

    private var jarItems: [BeanJarItem] {
        monthCheckIns.map { record in
            BeanJarItem(
                id: record.id,
                skin: record.beanSkin,
                label: record.spot?.name ?? "咖啡"
            )
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            // Month selector header
            HStack {
                Button {
                    HapticsManager.shared.selection()
                    selectedRecord = nil
                    onPreviousMonth()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Circle())
                }

                Spacer()
                VStack(spacing: 1) {
                    Text(monthLabel)
                        .font(CoffeeTheme.editorialTitle(17))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                    Text("物理玻璃咖啡豆罐")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
                Spacer()

                Button {
                    HapticsManager.shared.selection()
                    selectedRecord = nil
                    onNextMonth()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Circle())
                }
            }

            // 3-Layer Glass Jar Container
            VStack(spacing: 0) {
                // Warm natural cork / oak jar lid
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xC49A6C), Color(hex: 0x9C7248)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 158, height: 22)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                        )
                    Capsule()
                        .fill(Color.white.opacity(0.25))
                        .frame(width: 96, height: 3)
                        .offset(y: -4)
                }
                .zIndex(2)
                .offset(y: 6)

                // Glass Neck Ring
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .frame(width: 176, height: 10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.65), lineWidth: 1)
                    )
                    .zIndex(1)
                    .offset(y: 3)

                // Main Transparent Glass Jar Body
                ZStack {
                    // Layer 1: Soft translucent glass backing + subtle bottom depth
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    CoffeeTheme.surfaceSecondary.opacity(0.55),
                                    CoffeeTheme.surface.opacity(0.35),
                                    CoffeeTheme.roastAccent.opacity(0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    // Vintage coffee bag paper label centered in upper glass
                    VStack(spacing: 3) {
                        Text(vintageStampMonth)
                            .font(CoffeeTheme.receiptMono(10))
                            .tracking(1.6)
                            .foregroundStyle(CoffeeTheme.textSecondary)
                        Text("\(monthCheckIns.count) BEANS COLLECTED")
                            .font(CoffeeTheme.receiptMono(11).weight(.bold))
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(CoffeeTheme.canvas.opacity(0.82))
                    .clipShape(.rect(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.8)
                    )
                    .offset(y: -58)
                    .allowsHitTesting(false)

                    // Layer 2: Transparent SpriteKit 2D Physics World
                    SpriteView(scene: scene, options: [.allowsTransparency])
                        .clipShape(.rect(cornerRadius: 32, style: .continuous))
                        .padding(3)

                    // Empty jar gentle hint
                    if monthCheckIns.isEmpty {
                        Text("本月还未落豆\n记录一杯，听它掉进罐子里的声音")
                            .font(.system(size: 12))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .offset(y: 26)
                            .allowsHitTesting(false)
                    }

                    // Layer 3: Glass Specular Highlight Rim (Non-blocking overlay)
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.85),
                                    CoffeeTheme.borderSubtle.opacity(0.55),
                                    Color.white.opacity(0.45)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2.2
                        )
                        .allowsHitTesting(false)

                    // Curved glass left vertical specular reflection streak
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.55), Color.white.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 7, height: 148)
                        .offset(x: -102, y: -6)
                        .allowsHitTesting(false)
                }
                .frame(width: 244, height: 224)
                .shadow(color: Color.black.opacity(0.08), radius: 14, y: 8)
            }

            // Interactive Bean Memory Preview Card when user taps a bean inside the jar
            if let selectedRecord {
                Button {
                    HapticsManager.shared.lightTap()
                    onOpenCheckIn(selectedRecord)
                } label: {
                    HStack(spacing: 10) {
                        if let thumb = selectedRecord.coverPhoto?.thumbnailData ?? selectedRecord.coverPhoto?.imageData,
                           let img = UIImage(data: thumb) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(.rect(cornerRadius: 10, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selectedRecord.spot?.name ?? "咖啡馆")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(CoffeeTheme.textPrimary)
                                .lineLimit(1)
                            Text("\(selectedRecord.primaryDrink?.name ?? "打卡") · \(selectedRecord.visitedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.system(size: 11))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        ScoreBadgePill(score: selectedRecord.overallRating, compact: true)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    .padding(10)
                    .background(CoffeeTheme.surfaceSecondary)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }

            // Subtle interactive footer toolbar
            HStack(spacing: 10) {
                Button {
                    scene.applyShakeImpulse()
                } label: {
                    Label("摇一摇豆罐", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.roastAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Capsule())
                }

                Spacer()

                Button {
                    HapticsManager.shared.lightTap()
                    onShareJar()
                } label: {
                    Label("月度豆罐海报", systemImage: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(CoffeeTheme.surfaceSecondary)
                        .clipShape(Capsule())
                }
            }
            .buttonStyle(.plain)
        }
        .onAppear {
            scene.onSelectBean = { checkInID in
                if let matched = monthCheckIns.first(where: { $0.id == checkInID }) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        selectedRecord = matched
                    }
                }
            }
            scene.setMotionActive(true)
            scene.syncBeans(jarItems)
        }
        .onDisappear {
            scene.setMotionActive(false)
        }
        .onChange(of: jarItems) { _, newItems in
            scene.syncBeans(newItems)
        }
        .onChange(of: dropTrigger) { _, _ in
            scene.syncBeans(jarItems)
        }
    }

    private var monthLabel: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy 年 M 月"
        return f.string(from: monthDate)
    }

    private var vintageStampMonth: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM yyyy"
        return f.string(from: monthDate).uppercased()
    }
}
