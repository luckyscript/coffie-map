import CloudKit
import CoreData
import Foundation
import Observation
import SwiftData
import UIKit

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
    var isBootstrappingSchema: Bool = false
    var statusKind: StatusKind = .localFallback
    var statusHeadline: String = "本地离线存储模式"
    var statusDetail: String = "等待签名后自动启用 iCloud 同步"

    var setupStateText: String = "未开始"
    var exportStateText: String = "暂无上传记录"
    var importStateText: String = "暂无拉取记录"
    var lastProbeSummary: String = ""
    var lastErrorMessage: String?
    var lastSyncDate: Date?

    var onDidImportRemoteChanges: (@MainActor () -> Void)?
    private var pendingSchemaProbeCleanup: (@MainActor () -> Void)?

    private var notificationToken: NSObjectProtocol?

    init() {
        // Start observing BEFORE ModelContainer initializes so we never miss the initial .setup event or error!
        startObservingCloudEvents()
    }

    func markContainerInitialized(cloudKitActive: Bool, initError: String? = nil) {
        self.isCloudKitContainerActive = cloudKitActive
        if cloudKitActive {
            statusKind = .syncing
            statusHeadline = "CloudKit 容器已挂载"
            statusDetail = "容器：\(Self.containerIdentifier) · 等待首次同步..."
            Task { await probeCloudKitConnectivity() }
        } else if let initError {
            statusKind = .error
            statusHeadline = "CloudKit 初始化失败（已安全降级本地）"
            statusDetail = initError
            lastErrorMessage = initError
        } else {
            statusKind = .localFallback
            statusHeadline = "本地离线存储模式"
            statusDetail = "未检测到已签名的 iCloud 权限（模拟器无签名或未选 Team）"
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
                    statusHeadline = "已连接并同步至个人 iCloud"
                    lastProbeSummary = "[\(checkedTime)] 容器连通正常 · 已检测到 SwiftData 同步分区（\(zones.count) 个分区）"
                } else {
                    statusKind = .syncing
                    statusHeadline = "iCloud 容器连通，等待首次上传建表"
                    lastProbeSummary = "[\(checkedTime)] 容器连通正常，但云端尚未收到 CoreData 分区（请先打卡或点下方一键建表）"
                }

                if let lastSyncDate {
                    statusDetail = "最近完成同步：\(lastSyncDate.formatted(date: .omitted, time: .standard))"
                } else {
                    statusDetail = lastProbeSummary
                }

            case .noAccount:
                statusKind = .accountUnavailable
                statusHeadline = "设备未登录 iCloud"
                statusDetail = "[\(checkedTime)] 请在系统「设置」登录 Apple ID 并开启 iCloud 云盘"
                lastProbeSummary = statusDetail

            case .restricted:
                statusKind = .accountUnavailable
                statusHeadline = "iCloud 访问受限"
                statusDetail = "[\(checkedTime)] 受设备策略限制，当前仅本地存储"
                lastProbeSummary = statusDetail

            case .couldNotDetermine, .temporarilyUnavailable:
                statusKind = .accountUnavailable
                statusHeadline = "暂无法连接 Apple iCloud"
                statusDetail = "[\(checkedTime)] 请检查网络或稍后重试"
                lastProbeSummary = statusDetail

            @unknown default:
                break
            }
        } catch {
            statusKind = .error
            statusHeadline = "CloudKit 连通失败（点击查看原因）"
            statusDetail = "[\(checkedTime)] \(error.localizedDescription)"
            lastErrorMessage = error.localizedDescription
            lastProbeSummary = statusDetail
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
            statusDetail = "[\(stamp)] \(errorMessage)"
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
                statusHeadline = "正在初始化 CloudKit 容器..."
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
                statusDetail = "最近上传：\(stamp)"
                if let cleanup = pendingSchemaProbeCleanup {
                    // Wait 1.5s so schema export is fully committed, then remove temp probe records
                    Task {
                        try? await Task.sleep(for: .milliseconds(1500))
                        cleanup()
                    }
                }
            case .import:
                importStateText = "已拉取 (\(stamp))"
                statusKind = .synced
                statusHeadline = "已同步至个人 iCloud"
                statusDetail = "最近拉取：\(stamp)"
                onDidImportRemoteChanges?()
            @unknown default:
                break
            }
        }
    }
}
