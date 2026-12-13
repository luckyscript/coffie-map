import SwiftUI

/// Live floating bottom Walk Mode control card during an active Coffee Citywalk session.
struct CitywalkWalkOverlay: View {
    let route: CitywalkRoute
    let locationManager: LocationManager
    let onCheckInStop: (CitywalkStop) -> Void
    let onNavigateStop: (CitywalkStop) -> Void
    let onSkipStop: (CitywalkStop) -> Void
    let onEndWalk: () -> Void

    private var stops: [CitywalkStop] {
        route.sortedStops
    }

    private var nextStop: CitywalkStop? {
        route.nextPendingStop
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header row
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(CoffeeTheme.roastAccent)
                        .clipShape(Circle())
                    Text(route.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                        .lineLimit(1)
                }
                Spacer()
                Text("第 \(min(route.handledCount + 1, max(1, stops.count))) / \(stops.count) 站")
                    .font(CoffeeTheme.receiptMono(11).weight(.bold))
                    .foregroundStyle(CoffeeTheme.roastAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(CoffeeTheme.surfaceSecondary)
                    .clipShape(Capsule())

                Button("结束") {
                    onEndWalk()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CoffeeTheme.textSecondary)
            }

            // Progress dots rail (mirrors Dynamic Island expanded layout!)
            HStack(spacing: 4) {
                ForEach(Array(stops.enumerated()), id: \.element.id) { idx, stop in
                    let isCurrent = stop.id == nextStop?.id
                    Circle()
                        .fill(dotColor(for: stop, isCurrent: isCurrent))
                        .frame(width: isCurrent ? 11 : 8, height: isCurrent ? 11 : 8)
                        .overlay(
                            Circle()
                                .strokeBorder(CoffeeTheme.roastAccent.opacity(isCurrent ? 0.35 : 0), lineWidth: 3)
                        )
                    if idx < stops.count - 1 {
                        Rectangle()
                            .fill(stop.stopStatus == .checkedIn ? CoffeeTheme.openGreen : CoffeeTheme.borderSubtle)
                            .frame(height: 2)
                    }
                }
            }

            if let nextStop, let spot = nextStop.spot {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("下一站：\(spot.name)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .lineLimit(1)
                        Text(locationManager.formattedDistanceAndWalk(to: spot.coordinate) ?? spot.localizedAddress)
                            .font(.system(size: 12))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                HStack(spacing: 8) {
                    Button {
                        onNavigateStop(nextStop)
                    } label: {
                        Label("导航", systemImage: "location.north.line.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(CoffeeTheme.surfaceSecondary)
                            .clipShape(Capsule())
                    }

                    Button {
                        onSkipStop(nextStop)
                    } label: {
                        Text("跳过")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(CoffeeTheme.surfaceSecondary)
                            .clipShape(Capsule())
                    }

                    Button {
                        HapticsManager.shared.mediumTap()
                        onCheckInStop(nextStop)
                    } label: {
                        Label("抵达打卡", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(CoffeeTheme.roastAccent)
                            .clipShape(Capsule())
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .coffeeCard(padding: 14, cornerRadius: 22)
    }

    private func dotColor(for stop: CitywalkStop, isCurrent: Bool) -> Color {
        switch stop.stopStatus {
        case .checkedIn: CoffeeTheme.openGreen
        case .skipped: CoffeeTheme.textSecondary.opacity(0.45)
        case .pending: isCurrent ? CoffeeTheme.caramel : CoffeeTheme.borderSubtle
        }
    }
}

/// Celebratory modal when a Coffee Citywalk finishes.
struct CitywalkCompletedSheet: View {
    let route: CitywalkRoute
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .fill(CoffeeTheme.openGreen.opacity(0.14))
                        .frame(width: 84, height: 84)
                    Image(systemName: "figure.walk.circle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(CoffeeTheme.openGreen)
                }
                .padding(.top, 20)

                VStack(spacing: 6) {
                    Text("Citywalk 完走纪念")
                        .font(CoffeeTheme.editorialTitle(26))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                    Text(route.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }

                HStack(spacing: 0) {
                    VStack(spacing: 3) {
                        Text("\(route.completedCount) / \(route.sortedStops.count)")
                            .font(CoffeeTheme.metricNumber(22))
                        Text("打卡站点")
                            .font(.caption)
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    Divider().frame(height: 30)
                    VStack(spacing: 3) {
                        Text(String(format: "%.1f km", max(0.3, route.estimatedDistanceMeters / 1000.0)))
                            .font(CoffeeTheme.metricNumber(22))
                        Text("漫步里程")
                            .font(.caption)
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .coffeeCard(padding: 16, cornerRadius: 18)
                .padding(.horizontal, 16)

                Spacer()

                VStack(spacing: 10) {
                    Button {
                        dismiss()
                        appState.shareTarget = .citywalk(route)
                    } label: {
                        Label("生成 Citywalk 路线纪念长图", systemImage: "wand.and.stars")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(CoffeeTheme.roastAccent)
                            .clipShape(Capsule())
                    }

                    Button("返回咖啡地图") {
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                    .padding(.vertical, 8)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .background(CoffeeTheme.canvas)
        }
    }
}
