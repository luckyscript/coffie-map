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

                Section {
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
                        #if DEBUG
                        VStack(alignment: .leading, spacing: 5) {
                            diagnosticRow("容器 ID", CloudSyncMonitor.containerIdentifier)
                            diagnosticRow("初始化", cloudSyncMonitor.setupStateText)
                            diagnosticRow("上传 (Export)", cloudSyncMonitor.exportStateText)
                            diagnosticRow("拉取 (Import)", cloudSyncMonitor.importStateText)
                            if !cloudSyncMonitor.lastProbeSummary.isEmpty {
                                Text(cloudSyncMonitor.lastProbeSummary)
                                    .font(.caption2)
                                    .foregroundStyle(CoffeeTheme.textSecondary)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(.vertical, 2)
                        #endif

                        Button {
                            HapticsManager.shared.mediumTap()
                            Task { await cloudSyncMonitor.probeCloudKitConnectivity() }
                        } label: {
                            HStack {
                                if cloudSyncMonitor.isRefreshing {
                                    ProgressView().controlSize(.small)
                                    Text("正在刷新 iCloud 同步状态...")
                                } else {
                                    Label("刷新 iCloud 同步状态", systemImage: "arrow.triangle.2.circlepath")
                                }
                            }
                            .foregroundStyle(CoffeeTheme.roastAccent)
                        }
                        .disabled(cloudSyncMonitor.isRefreshing)

                        #if DEBUG
                        Button {
                            HapticsManager.shared.mediumTap()
                            cloudSyncMonitor.bootstrapAllSchemaTablesInDevelopment(context: context)
                        } label: {
                            HStack {
                                if cloudSyncMonitor.isBootstrappingSchema {
                                    ProgressView().controlSize(.small)
                                    Text("正在向 CloudKit 写入 10 张表并清理探针...")
                                } else {
                                    Label("一键初始化 10 张 CloudKit 表（开发调试）", systemImage: "icloud.and.arrow.up.fill")
                                }
                            }
                            .foregroundStyle(CoffeeTheme.caramel)
                            .fontWeight(.semibold)
                        }
                        .disabled(cloudSyncMonitor.isBootstrappingSchema)
                        #endif
                    }

                    Button("整理并合并多端重复标签") {
                        SeedDataService.deduplicateCloudSyncArtifacts(context: context)
                        HapticsManager.shared.success()
                    }
                    .foregroundStyle(CoffeeTheme.textPrimary)
                } header: {
                    Text("iCloud 跨设备自动同步")
                } footer: {
                    #if DEBUG
                    Text("开发调试提示：点击「一键初始化 10 张 CloudKit 表」并等待上方「上传 (Export)」显示已上传后，刷新 CloudKit Console 的 Development → Schema 即可看到全部 10 张 CD_* 表并执行 Deploy to Production。")
                    #else
                    Text("所有咖啡打卡与手账均加密存储在您的个人 iCloud 私有空间中，仅您本人可见。")
                    #endif
                }

                Section("本地数据与备份") {
                    HStack {
                        Label("本地存储", systemImage: "internaldrive")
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
                        Text("Coffie Map · 啡迹\(appVersionSuffix)")
                            .font(.system(size: 15, weight: .bold))
                        Text("融合照片气泡轻地图探索与物理玻璃咖啡豆罐收集体验的原生 iOS 精品咖啡手账，支持个人 iCloud 私有自动同步。")
                            .font(.caption)
                            .foregroundStyle(CoffeeTheme.textSecondary)

                        Text("APP 备案号：浙ICP备2023003511号-4A")
                            .font(.subheadline)
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .textSelection(.enabled)

                        if let filingURL = URL(string: "https://beian.miit.gov.cn/") {
                            Link("工信部备案查询", destination: filingURL)
                                .font(.subheadline)
                        }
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
                await cloudSyncMonitor.probeCloudKitConnectivity()
            }
        }
    }

    private var appVersionSuffix: String {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return ""
        }
        return " v\(version)"
    }

    #if DEBUG
    private func diagnosticRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.caption)
                .foregroundStyle(CoffeeTheme.textSecondary)
                .frame(width: 82, alignment: .leading)
            Text(value)
                .font(.caption.monospaced())
                .foregroundStyle(CoffeeTheme.textPrimary)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
    #endif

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
