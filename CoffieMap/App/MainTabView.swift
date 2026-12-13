import SwiftData
import SwiftUI

struct MainTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Environment(CloudSyncMonitor.self) private var cloudSyncMonitor

    @State private var locationManager = LocationManager()

    var body: some View {
        @Bindable var state = appState

        ZStack(alignment: .top) {
            TabView(selection: $state.selectedTab) {
                ExploreMapView(locationManager: locationManager)
                    .tabItem {
                        Label(MainTab.map.title, systemImage: MainTab.map.sfSymbol)
                    }
                    .tag(MainTab.map)

                JournalView()
                    .tabItem {
                        Label(MainTab.journal.title, systemImage: MainTab.journal.sfSymbol)
                    }
                    .tag(MainTab.journal)

                PassportView()
                    .tabItem {
                        Label(MainTab.passport.title, systemImage: MainTab.passport.sfSymbol)
                    }
                    .tag(MainTab.passport)
            }
            .tint(CoffeeTheme.roastAccent)

            // Global Celebratory Banners (Bean Drop Toast + Unlocked Milestone Badge)
            VStack(spacing: 8) {
                if let badge = appState.newlyUnlockedBadge {
                    badgeUnlockBanner(badge)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let savedRecord = appState.latestCheckInForToast {
                    beanDroppedToast(savedRecord)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: appState.newlyUnlockedBadge?.key)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: appState.latestCheckInForToast?.id)
        }
        .preferredColorScheme(appState.appearanceMode.colorScheme)
        .sheet(item: $state.checkInContext) { launchCtx in
            CheckInEditorSheet(launchContext: launchCtx, locationManager: locationManager)
        }
        .sheet(item: $state.shareTarget) { target in
            ShareStudioSheet(target: target)
        }
        .fullScreenCover(item: $state.focusSpot) { spot in
            CafeFocusView(spot: spot) { focusSeconds in
                appState.checkInContext = CheckInLaunchContext(
                    preselectedSpot: spot,
                    focusDurationSeconds: focusSeconds
                )
            }
        }
        .sheet(item: $state.completedWalkSummaryRoute) { route in
            CitywalkCompletedSheet(route: route)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $state.isSettingsPresented) {
            SettingsView(locationManager: locationManager)
        }
        .onAppear {
            SeedDataService.bootstrap(context: context)
            SeedDataService.deduplicateCloudSyncArtifacts(context: context)
            cloudSyncMonitor.onDidImportRemoteChanges = {
                SeedDataService.deduplicateCloudSyncArtifacts(context: context)
            }
        }
    }

    private func beanDroppedToast(_ record: CheckInRecord) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 18))
                .foregroundStyle(CoffeeTheme.caramel)

            VStack(alignment: .leading, spacing: 2) {
                Text("已入账 · 1 颗\(record.beanSkin.displayName)落入豆罐")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Text(record.spot?.name ?? "咖啡手账已更新")
                    .font(.system(size: 11))
                    .foregroundStyle(CoffeeTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            Button("生成海报") {
                HapticsManager.shared.lightTap()
                appState.latestCheckInForToast = nil
                appState.shareTarget = .checkIn(record)
            }
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(CoffeeTheme.roastAccent)
            .clipShape(Capsule())
        }
        .coffeeCard(padding: 12, cornerRadius: 18)
    }

    private func badgeUnlockBanner(_ badge: PassportBadgeDefinition) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color(hex: badge.accentHex).opacity(0.18))
                    .frame(width: 34, height: 34)
                Image(systemName: badge.sfSymbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: badge.accentHex))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("解锁咖啡护照徽章：\(badge.title)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoffeeTheme.textPrimary)
                Text(badge.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(CoffeeTheme.textSecondary)
            }
            Spacer()
        }
        .coffeeCard(padding: 12, cornerRadius: 18)
    }
}
