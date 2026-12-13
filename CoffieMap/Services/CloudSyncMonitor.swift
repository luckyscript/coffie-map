import CloudKit
import CoreData
import Foundation
import Observation

/// Observes live SwiftData/CloudKit Private DB sync events and iCloud account readiness.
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

    var isCloudKitContainerActive: Bool
    var statusKind: StatusKind = .localFallback
    var statusHeadline: String = "本地模式"
    var statusDetail: String = "等待签名后自动启用 iCloud 同步"
    var lastSyncDate: Date?

    var onDidImportRemoteChanges: (@MainActor () -> Void)?

    private var notificationToken: NSObjectProtocol?

    init(isCloudKitContainerActive: Bool) {
        self.isCloudKitContainerActive = isCloudKitContainerActive
        if isCloudKitContainerActive {
            statusKind = .syncing
            statusHeadline = "已启用 iCloud 私有同步"
            statusDetail = "正在连接 Apple CloudKit..."
            startObservingCloudEvents()
            Task { await refreshAccountStatus() }
        } else {
            statusKind = .localFallback
            statusHeadline = "本地离线存储模式"
            statusDetail = "请在 Xcode 中选择你的 Apple 开发者 Team 签名以激活 iCloud 同步"
        }
    }

    func refreshAccountStatus() async {
        guard isCloudKitContainerActive else { return }
        do {
            let status = try await CKContainer.default().accountStatus()
            switch status {
            case .available:
                if statusKind != .syncing {
                    statusKind = .synced
                }
                statusHeadline = "iCloud 私有同步已就绪"
                if let lastSyncDate {
                    statusDetail = "最近同步：\(lastSyncDate.formatted(date: .omitted, time: .shortened))"
                } else {
                    statusDetail = "已连接你的个人 iCloud，跨设备自动增量同步"
                }
            case .noAccount:
                statusKind = .accountUnavailable
                statusHeadline = "设备未登录 iCloud"
                statusDetail = "请在系统「设置」登录 Apple ID，当前数据已安全保存在本地"
            case .restricted:
                statusKind = .accountUnavailable
                statusHeadline = "iCloud 访问受限"
                statusDetail = "受屏幕使用时间或设备策略限制，当前降级为本地存储"
            case .couldNotDetermine, .temporarilyUnavailable:
                statusKind = .accountUnavailable
                statusHeadline = "暂无法连接 iCloud"
                statusDetail = "恢复网络后将自动续传同步，本地读写不受影响"
            @unknown default:
                break
            }
        } catch {
            statusKind = .error
            statusHeadline = "iCloud 状态检测异常"
            statusDetail = error.localizedDescription
        }
    }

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
        if let errorMessage {
            statusKind = .error
            statusHeadline = "iCloud 同步遇阻（已保留本地数据）"
            statusDetail = errorMessage
            return
        }

        if endDate == nil {
            statusKind = .syncing
            switch type {
            case .setup:
                statusHeadline = "正在初始化 iCloud 容器..."
            case .import:
                statusHeadline = "正在从 iCloud 拉取最新记录..."
            case .export:
                statusHeadline = "正在上传咖啡记忆至 iCloud..."
            @unknown default:
                statusHeadline = "正在与 iCloud 同步..."
            }
        } else {
            lastSyncDate = endDate
            statusKind = .synced
            statusHeadline = "已同步至个人 iCloud"
            statusDetail = "最近同步：\(endDate?.formatted(date: .omitted, time: .shortened) ?? "刚刚")"

            if type == .import {
                onDidImportRemoteChanges?()
            }
        }
    }
}
