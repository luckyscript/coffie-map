import SwiftData
import SwiftUI

struct SettingsView: View {
    let locationManager: LocationManager

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(CloudSyncMonitor.self) private var cloudSyncMonitor

    @Query private var spots: [CafeSpot]
    @Query private var checkIns: [CheckInRecord]

    @State private var backupURL: URL?

    var body: some View {
        @Bindable var state = appState

        NavigationStack {
            List {
                Section("视觉外观") {
                    Picker("主题模式", selection: $state.appearanceMode) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("当前位置") {
                    HStack {
                        Label("当前定位城市", systemImage: "location.fill")
                            .foregroundStyle(CoffeeTheme.textPrimary)
                        Spacer()
                        Text(locationManager.currentCityDisplayName)
                            .font(.subheadline)
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }

                    Button {
                        HapticsManager.shared.lightTap()
                        locationManager.refreshOnce()
                    } label: {
                        Label("重新获取当前位置", systemImage: "arrow.clockwise")
                            .foregroundStyle(CoffeeTheme.roastAccent)
                    }
                }

                Section("iCloud 跨设备自动同步") {
                    HStack(spacing: 12) {
                        syncStatusIcon
                        VStack(alignment: .leading, spacing: 3) {
                            Text(cloudSyncMonitor.statusHeadline)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(CoffeeTheme.textPrimary)
                            Text(cloudSyncMonitor.statusDetail)
                                .font(.caption)
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)

                    if cloudSyncMonitor.isCloudKitContainerActive {
                        Button {
                            HapticsManager.shared.lightTap()
                            Task { await cloudSyncMonitor.refreshAccountStatus() }
                        } label: {
                            Label("刷新 iCloud 同步状态", systemImage: "arrow.triangle.2.circlepath")
                                .foregroundStyle(CoffeeTheme.roastAccent)
                        }
                    }

                    Button("整理并合并多端重复标签") {
                        SeedDataService.deduplicateCloudSyncArtifacts(context: context)
                        HapticsManager.shared.success()
                    }
                    .foregroundStyle(CoffeeTheme.textPrimary)
                }

                Section("本地数据与备份") {
                    HStack {
                        Label("SwiftData 本地存储", systemImage: "internaldrive")
                        Spacer()
                        Text("\(spots.count) 家门店 / \(checkIns.count) 条手账")
                            .font(.caption)
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }

                    if let backupURL {
                        ShareLink(item: backupURL) {
                            Label("导出个人全量 JSON 备份", systemImage: "arrow.down.doc.fill")
                                .foregroundStyle(CoffeeTheme.roastAccent)
                        }
                    }
                }

                Section("关于 Coffie Map（啡迹）") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Coffie Map · 啡迹 v1.0.0")
                            .font(.system(size: 15, weight: .bold))
                        Text("融合照片气泡轻地图探索与物理玻璃咖啡豆罐收集体验的原生 iOS 精品咖啡手账，支持个人 iCloud 私有自动同步。")
                            .font(.caption)
                            .foregroundStyle(CoffeeTheme.textSecondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                backupURL = try? BackupExportService.exportBackupJSON(spots: spots, checkIns: checkIns)
            }
            .task {
                await cloudSyncMonitor.refreshAccountStatus()
            }
        }
    }

    @ViewBuilder
    private var syncStatusIcon: some View {
        switch cloudSyncMonitor.statusKind {
        case .syncing:
            ProgressView()
                .frame(width: 24, height: 24)
        case .synced:
            Image(systemName: "checkmark.icloud.fill")
                .font(.system(size: 22))
                .foregroundStyle(CoffeeTheme.openGreen)
        case .localFallback:
            Image(systemName: "icloud.slash")
                .font(.system(size: 20))
                .foregroundStyle(CoffeeTheme.caramel)
        case .accountUnavailable:
            Image(systemName: "exclamationmark.icloud.fill")
                .font(.system(size: 21))
                .foregroundStyle(CoffeeTheme.caramel)
        case .error:
            Image(systemName: "xmark.icloud.fill")
                .font(.system(size: 21))
                .foregroundStyle(CoffeeTheme.closedRed)
        }
    }
}
