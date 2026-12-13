import CloudKit
import CoreData
import Foundation
import Observation
import SwiftData
#if DEBUG
import UIKit
#endif

/// Observes live SwiftData/CloudKit Private DB sync events, performs real CKContainer probes,
/// and surfaces exact diagnostics (container ID, setup/export/import status, and any real errors).
@MainActor
@Observable
final class CloudSyncMonitor {
    enum StatusKind: Sendable {
        case syncing
        case synced
        case localFallback
        case accountUnavailable
        case error
    }

    static let containerIdentifier = "iCloud.com.rainonpiano.coffiemap"

    var isCloudKitContainerActive: Bool = false
    var isRefreshing: Bool = false
    #if DEBUG
    var isBootstrappingSchema: Bool = false
    #endif
    var statusKind: StatusKind = .localFallback
    var statusHeadline: String = "本地存储模式"
    var statusDetail: String = "记录安全保存在本机"

    var setupStateText: String = "未开始"
    var exportStateText: String = "暂无上传记录"
    var importStateText: String = "暂无拉取记录"
    var lastProbeSummary: String = ""
    var lastErrorMessage: String?
    var lastSyncDate: Date?

    var onDidImportRemoteChanges: (@MainActor () -> Void)?
    #if DEBUG
    private var pendingSchemaProbeCleanup: (@MainActor () -> Void)?
    #endif

    private var notificationToken: NSObjectProtocol?

    init() {
        // Start observing BEFORE ModelContainer initializes so we never miss the initial .setup event or error!
        startObservingCloudEvents()
    }

    func markContainerInitialized(cloudKitActive: Bool, initError: String? = nil) {
        self.isCloudKitContainerActive = cloudKitActive
        if cloudKitActive {
            statusKind = .syncing
            statusHeadline = "正在连接个人 iCloud..."
            statusDetail = "正在检查跨设备同步状态"
            Task { await probeCloudKitConnectivity() }
        } else if let initError {
            statusKind = .error
            statusHeadline = "iCloud 同步暂不可用（已保存在本地）"
            #if DEBUG
            statusDetail = initError
            #else
            statusDetail = "您的所有打卡记录仍安全保存在本机"
            #endif
            lastErrorMessage = initError
        } else {
            statusKind = .localFallback
            statusHeadline = "本地离线存储模式"
            #if DEBUG
            statusDetail = "未检测到已签名的 iCloud 权限（模拟器无签名或未选 Team）"
            #else
            statusDetail = "当前仅本地存储，记录安全保存在本机"
            #endif
        }
    }

    /// Performs a REAL CloudKit Private Database connectivity & zone probe so tapping Refresh always gives clear feedback.
    func probeCloudKitConnectivity() async {
        guard isCloudKitContainerActive else { return }
        isRefreshing = true
        let checkedTime = Date().formatted(date: .omitted, time: .standard)
        defer { isRefreshing = false }

        let container = CKContainer(identifier: Self.containerIdentifier)
        do {
            let account = try await container.accountStatus()
            switch account {
            case .available:
                // Actively ping privateCloudDatabase to verify the container actually exists & is provisioned!
                let zones = try await container.privateCloudDatabase.allRecordZones()
                let hasCoreDataZone = zones.contains { $0.zoneID.zoneName.contains("com.apple.coredata") }
                lastErrorMessage = nil

                if hasCoreDataZone {
                    statusKind = .synced
                    statusHeadline = "已同步至个人 iCloud"
                    lastProbeSummary = "[\(checkedTime)] 容器连通正常 · 已检测到 SwiftData 同步分区（\(zones.count) 个分区）"
                } else {
                    statusKind = .syncing
                    statusHeadline = "已连接个人 iCloud"
                    lastProbeSummary = "[\(checkedTime)] 容器连通正常，等待首次记录上传"
                }

                if let lastSyncDate {
                    statusDetail = "最近同步：\(lastSyncDate.formatted(date: .omitted, time: .shortened))"
                } else {
                    statusDetail = hasCoreDataZone ? "跨设备加密自动同步已开启" : "记录第一杯咖啡后将自动开始云端同步"
                }

            case .noAccount:
                statusKind = .accountUnavailable
                statusHeadline = "设备未登录 iCloud"
                statusDetail = "请在系统「设置」登录 Apple ID 并开启 iCloud 云盘"
                lastProbeSummary = "[\(checkedTime)] \(statusDetail)"

            case .restricted:
                statusKind = .accountUnavailable
                statusHeadline = "iCloud 访问受限"
                statusDetail = "受设备策略限制，当前仅保存在本地"
                lastProbeSummary = "[\(checkedTime)] \(statusDetail)"

            case .couldNotDetermine, .temporarilyUnavailable:
                statusKind = .accountUnavailable
                statusHeadline = "暂无法连接 Apple iCloud"
                statusDetail = "请检查网络连接或稍后重试"
                lastProbeSummary = "[\(checkedTime)] \(statusDetail)"

            @unknown default:
                break
            }
        } catch {
            statusKind = .error
            statusHeadline = "iCloud 连接暂不可用"
            #if DEBUG
            statusDetail = "[\(checkedTime)] \(error.localizedDescription)"
            #else
            statusDetail = "请检查网络或 iCloud 设置后重试"
            #endif
            lastErrorMessage = error.localizedDescription
            lastProbeSummary = "[\(checkedTime)] \(error.localizedDescription)"
        }
    }

    #if DEBUG
    /// Inserts one temporary full-field record per @Model so SwiftData/CloudKit exports all 10 CD_* Record Types
    /// and every optional attribute into CloudKit Development Schema, then automatically cleans up the temp records.
    func bootstrapAllSchemaTablesInDevelopment(context: ModelContext) {
        guard isCloudKitContainerActive, !isBootstrappingSchema else { return }
        isBootstrappingSchema = true
        statusKind = .syncing
        statusHeadline = "正在向 CloudKit 写入 10 张表结构..."
        statusDetail = "写入临时全字段探针中，同步完成后会自动删除临时记录"

        let probeTag = CafeTag(
            key: "__schema_probe_tag__",
            displayName: "__probe__",
            category: .custom,
            sfSymbol: "tag",
            isBuiltIn: false
        )
        context.insert(probeTag)

        let probeSpot = CafeSpot(
            mapItemIdentifier: "probe-map-id",
            name: "__schema_probe_spot__",
            localizedAddress: "probe-address",
            city: "probe-city",
            district: "probe-district",
            countryCode: "CN",
            latitude: 31.2,
            longitude: 121.4,
            coordinateSource: .appleMapKit,
            userStatus: .visited,
            businessStatus: .active,
            isFavorite: true,
            isSeedData: true,
            seedPackId: "probe",
            personalNote: "probe-note",
            estimatedAvgPrice: 38.0,
            currencyCode: "CNY",
            openingHoursText: "09:00-18:00"
        )
        probeSpot.phoneNumber = "000"
        probeSpot.websiteURL = "https://example.com"
        probeSpot.remoteCommunityPlaceId = "probe-remote"
        probeSpot.tags = [probeTag]
        context.insert(probeSpot)

        let probeCheckIn = CheckInRecord(
            spot: probeSpot,
            visitedAt: Date(),
            overallRating: 5.0,
            flavorRating: 5.0,
            ambianceRating: 5.0,
            workFriendlyRating: 4.5,
            serviceRating: 5.0,
            notes: "probe-notes",
            totalCost: 42.0,
            currencyCode: "CNY",
            focusDurationSeconds: 1500,
            linkedCitywalkStopId: UUID()
        )
        context.insert(probeCheckIn)

        let probeDrink = DrinkEntry(
            checkIn: probeCheckIn,
            sortOrder: 0,
            name: "probe-drink",
            brewMethod: .pourover,
            price: 42.0,
            temperature: .hot,
            beanOrigin: "Ethiopia",
            beanVariety: "Geisha",
            processMethod: "Washed",
            roastLevel: 2,
            flavorKeys: ["floral.jasmine"],
            tastingComment: "probe"
        )
        context.insert(probeDrink)

        let tinyRenderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        let tinyData = tinyRenderer.jpegData(withCompressionQuality: 0.7) { ctx in
            UIColor.brown.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let probePhoto = CheckInPhoto(
            checkIn: probeCheckIn,
            sortOrder: 0,
            isCover: true,
            imageData: tinyData,
            thumbnailData: tinyData,
            capturedAt: Date(),
            exifLatitude: 31.2,
            exifLongitude: 121.4
        )
        context.insert(probePhoto)

        let probeList = CafeList(title: "__schema_probe_list__", subtitle: "probe", iconName: "sparkles", accentHex: "5C3A21", sortOrder: 999)
        probeList.isShared = true
        probeList.shareURLString = "https://example.com"
        context.insert(probeList)

        let probeListItem = CafeListItem(list: probeList, spot: probeSpot, sortOrder: 0, recommendReason: "probe")
        context.insert(probeListItem)

        let probeRoute = CitywalkRoute(title: "__schema_probe_route__", status: .completed, estimatedDistanceMeters: 1000, estimatedWalkingSeconds: 600)
        probeRoute.startedAt = Date()
        probeRoute.completedAt = Date()
        context.insert(probeRoute)

        let probeStop = CitywalkStop(route: probeRoute, spot: probeSpot, orderIndex: 0, stopStatus: .checkedIn)
        probeStop.linkedCheckInId = probeCheckIn.id
        context.insert(probeStop)

        let probeBadge = AchievementState(badgeKey: "__schema_probe_badge__", unlockedAt: Date(), isNotified: true)
        context.insert(probeBadge)

        try? context.save()

        let cleanup: @MainActor () -> Void = { [weak self] in
            context.delete(probeBadge)
            context.delete(probeStop)
            context.delete(probeRoute)
            context.delete(probeListItem)
            context.delete(probeList)
            context.delete(probePhoto)
            context.delete(probeDrink)
            context.delete(probeCheckIn)
            context.delete(probeSpot)
            context.delete(probeTag)
            try? context.save()
            self?.isBootstrappingSchema = false
            self?.pendingSchemaProbeCleanup = nil
            Task { await self?.probeCloudKitConnectivity() }
        }
        pendingSchemaProbeCleanup = cleanup

        // Fallback cleanup after 12s in case export finishes silently or device is offline
        Task {
            try? await Task.sleep(for: .seconds(12))
            if self.pendingSchemaProbeCleanup != nil {
                cleanup()
            }
        }
    }
    #endif

    private func startObservingCloudEvents() {
        notificationToken = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else {
                return
            }
            let eventType = event.type
            let endDate = event.endDate
            let errorMessage = event.error?.localizedDescription

            Task { @MainActor [weak self] in
                self?.handleCloudEvent(type: eventType, endDate: endDate, errorMessage: errorMessage)
            }
        }
    }

    private func handleCloudEvent(
        type: NSPersistentCloudKitContainer.EventType,
        endDate: Date?,
        errorMessage: String?
    ) {
        let stamp = (endDate ?? Date()).formatted(date: .omitted, time: .standard)

        if let errorMessage {
            lastErrorMessage = errorMessage
            statusKind = .error
            statusHeadline = "iCloud 同步遇阻（数据已安全保存在本地）"
            #if DEBUG
            statusDetail = "[\(stamp)] \(errorMessage)"
            #else
            statusDetail = "稍后将自动重试同步"
            #endif
            switch type {
            case .setup: setupStateText = "失败：\(errorMessage)"
            case .export: exportStateText = "失败：\(errorMessage)"
            case .import: importStateText = "失败：\(errorMessage)"
            @unknown default: break
            }
            return
        }

        if endDate == nil {
            statusKind = .syncing
            switch type {
            case .setup:
                setupStateText = "初始化中..."
                statusHeadline = "正在准备 iCloud 同步..."
            case .import:
                importStateText = "拉取中..."
                statusHeadline = "正在从 iCloud 拉取最新记录..."
            case .export:
                exportStateText = "上传中..."
                statusHeadline = "正在上传咖啡记忆至 iCloud..."
            @unknown default:
                statusHeadline = "正在与 iCloud 同步..."
            }
        } else {
            lastErrorMessage = nil
            lastSyncDate = endDate
            switch type {
            case .setup:
                setupStateText = "已完成 (\(stamp))"
            case .export:
                exportStateText = "已上传 (\(stamp))"
                statusKind = .synced
                statusHeadline = "已同步至个人 iCloud"
                statusDetail = "最近同步：\((endDate ?? Date()).formatted(date: .omitted, time: .shortened))"
                #if DEBUG
                if let cleanup = pendingSchemaProbeCleanup {
                    // Wait 1.5s so schema export is fully committed, then remove temp probe records
                    Task {
                        try? await Task.sleep(for: .milliseconds(1500))
                        cleanup()
                    }
                }
                #endif
            case .import:
                importStateText = "已拉取 (\(stamp))"
                statusKind = .synced
                statusHeadline = "已同步至个人 iCloud"
                statusDetail = "最近同步：\((endDate ?? Date()).formatted(date: .omitted, time: .shortened))"
                onDidImportRemoteChanges?()
            @unknown default:
                break
            }
        }
    }
}
