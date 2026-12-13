# Coffie Map（啡迹）— 数据模型与 iOS 技术架构参考

> 关联主文档：[产品需求文档 (PRD)](PRD.md) · [交互原型与视觉规范](INTERACTION_DESIGN.md)
> 本文档面向 **iOS 18.0+ / Swift 6 / SwiftUI** 原生工程落地，提供可直接映射为 Xcode 工程的领域模型、SwiftData + CloudKit 兼容设计、Apple MapKit 国内外坐标与 POI 融合策略，以及多 Extension 扩展架构。

---

## 1. 技术栈选型与架构原则

### 1.1 核心原则
1. **100% Apple 原生优先，零重型第三方 SDK**：不引入高德/百度/Google 商业地图 SDK，不引入 Firebase 等重型依赖，确保安装包精简、编译迅捷、无外部配额账单与隐私合规风险。
2. **离线优先（Offline-First）**：一切读写先落本地 `SwiftData`，`CloudKit` 作为异步无感同步层，无网络时 100% 可查询收藏与记录打卡。
3. **面向 V2 的松耦合仓储抽象**：核心业务层面向 Repository 协议编程，V1 绑定本地/私有 CloudKit，V2 无痛接入社区公共数据源。

### 1.2 推荐技术栈清单

| 技术层级 | 推荐框架 / 方案 | 应用职责 |
| :--- | :--- | :--- |
| **UI 与动效** | `SwiftUI` + `Swift Charts` + `ImageRenderer` | 声明式界面、消费/品味图表、Share Studio 3x 高清海报离屏渲染 |
| **物理引擎与触觉** | `SpriteKit` (`SpriteView`) + `CoreMotion` + `CoreHaptics` | 透明玻璃咖啡豆罐 2D 刚体掉落与重力滚动碰撞、颗粒感细腻触觉反馈（零第三方引擎） |
| **地图与地理服务** | `MapKit for SwiftUI` (`Map`, `MKLocalSearch`, `MKDirections`, `MKMapSnapshotter`, `MKLookAroundSceneRequest`) + `CoreLocation` (`CLLocationUpdate`, `CLMonitor`) | 国内外全功能降噪轻底图、照片气泡聚合、POI 搜索、步行路线、街景预览与到站围栏 |
| **持久化与云同步** | `SwiftData` + `CloudKit` (Private DB) | 结构化数据存储、跨 iPhone/iPad 自动增量同步 |
| **系统生态扩展** | `WidgetKit` + `ActivityKit` + `AppIntents` + `ShareExtension` | 桌面/锁屏/控制中心小组件、灵动岛实时活动、Siri 快捷打卡、外部分享收藏 |
| **图片与元数据** | `PhotosUI` (`PHPickerViewController`) + `ImageIO` (`CGImageSource`) | 最小权限选图、本地读取拍摄时间与 GPS EXIF、HEIC 分级压缩 |
| **架构模式** | `@Observable` (Observation Framework) + Feature Modules + Local Swift Package (`CoffieCore`) | 轻量清晰、支持 Xcode Previews 与单元测试、主 App 与扩展共享代码 |

---

## 2. 核心领域数据模型（SwiftData + CloudKit）

### 2.1 SwiftData 兼容 CloudKit 的建模铁律
> [!IMPORTANT]
> 为保证 V1 开箱即支持 `CloudKit` 私有自动同步且不触发运行时迁移崩溃，所有 `@Model` 实体严格遵守以下 4 条约束：
> 1. **禁止使用 `@Attribute(.unique)`**：CloudKit 不支持唯一约束；门店去重在业务逻辑层（Repository）完成。
> 2. **所有非可选属性必须具备默认值**（或全部可为 `nil`），满足 CloudKit 宽松 Schema 要求。
> 3. **所有关联关系均声明为 Optional，且显式标注反向关系 `@Relationship(inverse:)`**。
> 4. **照片二进制大对象标注 `@Attribute(.externalStorage)`**，配合压缩策略避免 SQLite 主库膨胀。

### 2.2 实体关系图（ER Diagram）

```mermaid
erDiagram
    CafeSpot ||--o{ CheckInRecord : "has visits"
    CafeSpot }o--o{ CafeTag : "tagged with"
    CafeSpot ||--o{ CafeListItem : "referenced in"
    CafeSpot ||--o{ CitywalkStop : "visited by"

    CheckInRecord ||--o{ DrinkEntry : "includes drinks"
    CheckInRecord ||--o{ CheckInPhoto : "contains photos"

    CafeList ||--o{ CafeListItem : "organizes"
    CitywalkRoute ||--o{ CitywalkStop : "sequences"

    CafeSpot {
        UUID id PK
        String mapItemIdentifier "iOS 18 MKMapItem Place ID"
        String name
        String localizedAddress
        String city
        String district
        String countryCode
        Double latitude
        Double longitude
        String coordinateSource "appleMapKit / wgs84 / gcj02"
        String userStatus "wishlist / visited / none"
        String businessStatus "active / tempClosed / closed / relocated"
        Bool isFavorite
        Bool isSeedData
        String seedPackId
        String personalNote
        Decimal estimatedAvgPrice
        String currencyCode
        String remoteCommunityPlaceId "Reserved for V2"
        Date createdAt
        Date updatedAt
    }

    CafeTag {
        UUID id PK
        String key "e.g. brew.pourover"
        String displayName
        String category "6 preset categories"
        String sfSymbol
        Bool isBuiltIn
    }

    CheckInRecord {
        UUID id PK
        Date visitedAt
        Double overallRating "0.5 step, 0.5-5.0"
        Double flavorRating
        Double ambianceRating
        Double workFriendlyRating
        Double serviceRating
        String notes
        Decimal totalCost
        String currencyCode
        String visibility "private / friends / public"
        Int focusDurationSeconds "Optional Cafe Focus time"
        UUID linkedCitywalkStopId
        Date createdAt
        Date updatedAt
    }

    DrinkEntry {
        UUID id PK
        String name
        String brewMethod "pourover / espresso / special / coldbrew"
        Decimal price
        String temperature "hot / iced"
        String beanOrigin
        String beanVariety
        String processMethod
        Int roastLevel "1-5 optional"
        String flavorTagKeysCSV "SCA flavor keys"
        String tastingComment
    }

    CheckInPhoto {
        UUID id PK
        Int sortOrder
        Bool isCover
        Data imageData "ExternalStorage HEIC <= 2048px"
        Data thumbnailData "Inline JPEG/HEIC <= 400px"
        Date capturedAt
        Double exifLatitude
        Double exifLongitude
    }

    CafeList {
        UUID id PK
        String title
        String subtitle
        String iconName
        String accentHex
        Int sortOrder
        Bool isShared
        String shareURLString "Reserved for V1.5"
        Date createdAt
    }

    CafeListItem {
        UUID id PK
        Int sortOrder
        String recommendReason
        Date addedAt
    }

    CitywalkRoute {
        UUID id PK
        String title
        String status "planning / active / completed"
        Double estimatedDistanceMeters
        Double estimatedWalkingSeconds
        Date startedAt
        Date completedAt
    }

    CitywalkStop {
        UUID id PK
        Int orderIndex
        String stopStatus "pending / checkedIn / skipped"
        UUID linkedCheckInId
    }

    AchievementState {
        UUID id PK
        String badgeKey
        Date unlockedAt
        Bool isNotified
    }
```

### 2.3 关键字段设计说明
- **`CafeSpot.mapItemIdentifier`**：利用 iOS 18 新增的 `MKMapItem.Identifier` 持久化标识符，可精确关联 Apple Maps 底层 POI，解决店名细微变更导致的重复匹配问题。
- **`CafeSpot.userStatus` 与 `businessStatus` 解耦**：门店「已歇业（`permanentlyClosed`）」不会覆盖用户的「已打卡（`visited`）」状态，保证个人手账和足迹热力图完整留存历史记忆。
- **`DrinkEntry.flavorTagKeysCSV`**：出于 CloudKit 同步对基础标量类型最稳定的工程考量，将多选风味键序列化为逗号分隔的标准键字符串（如 `"floral.jasmine,citrus.bergamot,tea.black"`），在 Swift 计算属性中暴露为 `[FlavorTag]` 强类型数组。
- **`CheckInPhoto` 双图分层**：
  - `imageData`：长边等比缩放到 `≤ 2048px`，HEIC 质量 `0.78`，配合 `@Attribute(.externalStorage)` 外部存储，单张约 `200~450KB`。
  - `thumbnailData`：长边 `≤ 400px`（约 `25~45KB`），让手账瀑布流与小组件列表实现 120fps 零卡顿极速加载，避免滚动时实时解码大图。

---

## 3. Apple MapKit 国内外坐标系与双层 POI 融合策略

### 3.1 中国大陆（GCJ-02）与海外（WGS-84）协同机制
这是在中国大陆做全球通用 iOS 地图应用最容易踩坑的技术细节，架构上严格执行以下规范：

1. **原生闭环零偏移原则**：
   - 在中国大陆，Apple MapKit 底层由高德数据驱动；在海外，由 Apple Maps 原生驱动。
   - **规则**：凡由 `MKLocalSearch`、`MKMapView` 长按选点或 Apple Maps 分享链接取得的坐标，均直接原样保存为 `coordinateSource = .appleMapKit`，渲染时直接交给原生 SwiftUI `Map`，系统自动保证中国大陆与海外所有标注精准贴合道路与建筑，**切勿对 MapKit 自身返回的坐标做二次手动纠偏**。
2. **外部坐标入口（EXIF / 第三方导入）处理**：
   - iPhone 相机写入照片 EXIF 的 GPS 与 `CLLocationManager` 原始经纬度均为国际标准 **WGS-84**。
   - 当用户通过照片 EXIF 匹配国内门店时：先判断坐标是否落在中国大陆地理多边形内；若是，仅在内存中对 EXIF 坐标进行一次轻量 WGS-84 → GCJ-02 投影转换后再与国内 `MKMapItem` 计算距离匹配（阈值 `120m`），即可精准命中对应咖啡馆。
3. **外部导航 App 跳转适配表**：
   - **Apple 地图**：通过 `MKMapItem.openInMaps(launchOptions:)` 直连（最优，国内外零偏移）。
   - **高德地图（`iosamap://path`）**：门店坐标源自国内 MapKit 时已是 GCJ-02，URL 参数传 `dev=0`（无需高德再偏）；若为用户手工输入的 WGS-84 坐标则传 `dev=1`。
   - **百度地图（`baidumap://map/direction`）**：显式传 `coord_type=gcj02`，由百度客户端内部转 BD-09。
   - **Google Maps（`comgooglemaps://`）**：海外门店本身为 WGS-84 直接传入，国内区域仅当用户主动点击时提示可能存在轻微底图偏移。

### 3.2 双层 POI 合并与去重算法
地图可视区域内可能同时存在「用户本地 `CafeSpot`」「内置精选种子 `SeedCafe`」「实时 `MKLocalSearch` 结果」，通过 `MapAnnotationMerger` 统一消重输出渲染数组：

```mermaid
flowchart TD
    S1["1. 本地 SwiftData (CafeSpot)"] --> Merger["MapAnnotationMerger (内存合并去重引擎)"]
    S2["2. 精选种子包 (JSON Seed Pack)"] --> Merger
    S3["3. 实时检索 (MKLocalSearch)"] --> Merger

    Merger --> Rule1{"mapItemIdentifier 相同?"}
    Rule1 -->|"是"| Dedup["保留高优先级实体（本地 > 种子 > 实时发现）"]
    Rule1 -->|"否"| Rule2{"距离 < 45m 且 规范化店名相似度 ≥ 0.75?"}
    Rule2 -->|"是"| Dedup
    Rule2 -->|"否"| KeepBoth["作为独立门店保留"]

    Dedup --> Filter["应用 6 大维度标签与图层筛选"]
    KeepBoth --> Filter
    Filter --> Render["输出至 SwiftUI Map (带聚合渲染)"]
```

- **轻底图降噪与照片气泡性能保障**：
  - **底图配置**：SwiftUI `Map` 默认应用 `.mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))`，隐去系统杂乱商业 POI 并柔化底图饱和度，完美呈现小红书式的清爽视觉呼吸感。
  - **照片气泡缓存策略**：地图上的拍立得缩略图气泡（`44×44pt @3x`）统一通过内存 LRU 缓存（`NSCache<NSUUID, UIImage>`）异步降采样解码自 `CheckInPhoto.thumbnailData`，避免主线程解码与大量照片标注同时渲染导致的内存峰值。
  - **网格聚合**：当视野内门店数量超过 60 家或缩放跨度 `latitudeDelta > 0.08` 时，启用轻量网格空间聚合（Grid-based Spatial Clustering，时间复杂度 `O(N)`），聚合节点取簇内最高分 2 张封面缩略图合成「堆叠照片簇」，确保 200~1000 家门店下拖拽缩放稳定 120fps。

### 3.3 物理玻璃豆罐实现架构（SpriteKit + CoreMotion + CoreHaptics）
为复刻「我的番茄（FocusPomo）」零卡顿、低功耗、无第三方依赖的物理微拟物收集体验，完全使用 Apple 原生框架实现：

1. **三层视觉合成（SwiftUI × SpriteKit）**：
   - **底层**：玻璃瓶背板微妙渐层阴影 + 复古月度纸质封签。
   - **中层**：`SpriteView(scene: beanJarScene, options: [.allowsTransparency])`，承载透明背景 2D 物理世界。
   - **顶层**：玻璃外壁高光折射描边（`.allowsHitTesting(false)`），让堆叠的咖啡豆自然呈现「被封装在透亮玻璃罐中」的景深感。
2. **刚体物理与交互契约**：
   - **瓶壁边界**：使用 `SKPhysicsBody(edgeLoopFrom: jarInnerPath)` 构建与圆角瓶身完全贴合的刚体边界。
   - **咖啡豆节点**：每条月度 `CheckInRecord` 映射 1 颗 `SKSpriteNode`（按首杯饮品的 `brewMethod` 与 `roastLevel` 选择 4 套微拟物贴图皮肤），绑定弹性 `restitution = 0.28`、摩擦 `friction = 0.45`，并在 `node.userData["checkInId"]` 挂载记录 ID；用户轻点屏幕时经 `nodes(at:)` 精准反查并弹出该杯的微型记忆卡片。
   - **重力感应摇晃**：页面可见时启动 `CMMotionManager`（采样率 `30Hz`），将设备重力向量平滑滤波后实时赋给 `physicsWorld.gravity`；切出 Tab 或 App 退后台时立即 `stopDeviceMotionUpdates()` 并暂停 `SKScene`，做到 **0 后台耗电**。
   - **颗粒触觉反馈**：在 `SKPhysicsContactDelegate.didBegin(_:)` 中监听冲量 `contact.collisionImpulse > threshold`，按冲量大小映射 `CoreHaptics` 短促敲击强度，并内置 `60ms` 节流冷却窗，防止大量豆子同时碰撞造成马达过载嗡鸣。
   - **刚体数量封顶保护**：单月豆罐上限渲染 `80` 颗活跃物理豆（远超常规月度饮用量）；极端场景下超出的早期豆子自动合成为底层静态堆叠纹理，确保全系机型稳定 120fps。

---

## 4. 多目标模块化架构与系统扩展（Xcode Targets）

### 4.1 工程模块拓扑图

```mermaid
flowchart TB
    subgraph Shared["本地 Swift Package · CoffieCore"]
        Models["SwiftData Models & Schema"]
        Design["DesignTokens (颜色/字体/触觉)"]
        Services["MapMerger / EXIFParser / RouteOptimizer / BadgeEngine"]
        CardUI["ShareCardViews (ImageRenderer 共享视图)"]
    end

    subgraph Storage["App Group 共享容器 (group.com.kay.coffiemap)"]
        DB["default.store (SwiftData + CloudKit Private)"]
        Snapshot["WidgetSnapshotCache (轻量 JSON/缩略图缓存)"]
    end

    App["Target 1: CoffieMapApp (主应用)"]
    Widget["Target 2: CoffieWidgets (桌面/锁屏/控制中心 + 灵动岛)"]
    ShareExt["Target 3: CoffieShareExtension (系统分享收藏)"]
    Intents["App Intents (Siri / Action Button)"]

    App --> Shared
    Widget --> Shared
    ShareExt --> Shared
    App --> Intents

    App <--> Storage
    Widget --> Storage
    ShareExt --> Storage
    Intents <--> Storage
```

### 4.2 系统扩展关键工程规范

#### 1. WidgetKit（桌面 / 锁屏 / iOS 18 控制中心）
- **数据共享机制**：SwiftData 持久化文件置于 App Group 共享目录；同时主 App 每次完成打卡、收藏变更或到达新区域时，异步写入一份极轻量的 `WidgetSnapshot.json`（含本月杯数/花费、最近 1 条打卡缩略图路径、前 5 家想去门店坐标）并调用 `WidgetCenter.shared.reloadAllTimelines()`，规避 Widget 30MB 严格内存上限被大图撑爆。
- **刷新策略**：采用 `.after(Date().addingTimeInterval(3600))` 常规策略 + 主 App 写操作主动刷新，兼顾电量与实时性。

#### 2. ActivityKit（Citywalk 灵动岛实时活动 · V1.5）
核心 `ActivityAttributes` 契约参考：
```swift
struct CitywalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var currentStopIndex: Int        // 当前目标站索引 (1-based)
        var totalStops: Int              // 总站数
        var nextCafeName: String         // 下一站咖啡馆名
        var remainingMeters: Int         // 步行剩余米数
        var estimatedMinutes: Int        // 步行预估分钟数
        var completedStopNames: [String] // 已打卡站点简名
        var isArrivedNearStop: Bool      // 是否已进入 80m 抵达围栏
    }

    var routeId: UUID
    var routeTitle: String               // 如 "安福路咖啡漫步"
}
```
- **交互按钮**：展开态与锁屏上的「抵达打卡」「打开导航」均通过 `LiveActivityIntent`（`AppIntent`）与 Deep Link（`coffiemap://checkin?spotId=...&routeId=...`）直接路由至对应门店打卡页。
- **功耗控制**：漫步模式利用 `CLLocationUpdate.liveUpdates(.fitness)` + `CLMonitor` 地理围栏；仅当距离变化 `≥ 80m`、预估时间变化 `≥ 1min` 或切换站点时调用 `activity.update(...)`，避免高频刷屏触发系统限流。

#### 3. Share Extension（外部快速收藏 · V1.5）
- 接收 `public.url`、`public.plain-text`、`com.apple.mapkit.map-item` 三类输入。
- 解析策略：
  1. 若来自 Apple Maps，直接读取 `MKMapItem` 或坐标链接（零误差）。
  2. 若来自小红书/大众点评/Safari 复制分享，通过轻量正则提取门店标题关键字 → 调用 `MKLocalSearch` 列出前 3 个最匹配候选店 → 用户在轻弹窗点选即刻写入共享 SwiftData 的「想去」列表。

---

## 5. V1 → V2 演进技术路线与避坑说明

### 5.1 为什么 V1.5 清单分享建议避开 SwiftData 原生 `CKShare` 深坑？
- **真实工程权衡**：截至 iOS 18，`SwiftData` 对 `CloudKit` 私有数据库（Private DB）的自动同步已非常稳定，但原生尚未完全开放类似 `CoreData` 级别的 `CKShare` 共享数据库（Shared DB）协作封装。
- **务实替代方案（V1.5 零后端实现清单分享）**：
  1. **离线 `.coffielist` 分享包（首选，100% 离线可靠）**：注册自定义 `UTType`（`com.kay.coffiemap.list`），导出轻量化 JSON（仅含清单名、各店名/地址/坐标/标签/推荐语，不含私密照片与消费），通过微信/AirDrop 一键互传并支持点击直接导入。
  2. **只读 CloudKit Public 快照链接（进阶）**：点击「生成在线分享链接」时，将清单 JSON 快照单向写入 `CKContainer.default().publicCloudDatabase` 的一条 `SharedListSnapshot` 记录并生成深度链接；好友打开后只读拉取预览与复制，无需复杂的多人写冲突合并。

### 5.2 V2.0 社区后端演进接口预留
- 业务层通过 `CafeRepositoryProtocol` 与 `CommunitySyncServiceProtocol` 解耦：
  - **V1 实现**：`LocalSwiftDataCafeRepository`（读写本地 SwiftData + Private CloudKit）。
  - **V2 扩展**：接入 `Sign in with Apple` JWT 认证 + 后端服务（推荐使用 **Supabase + PostGIS** 处理地理半径查询与众包标签统计，或使用轻量 CloudKit Public DB）；通过 `CafeSpot.remoteCommunityPlaceId` 双向关联个人记录与社区公共词条。

---

## 6. 隐私安全、数据自主权与 App Store 合规

### 6.1 最小化权限清单
| 系统权限 | 使用时机 | 拒绝后降级策略 |
| :--- | :--- | :--- |
| **定位（仅使用期间）** `NSLocationWhenInUseUsageDescription` | 首次在地图点击定位按钮、开启「附近探索」或发起 Citywalk 时触发 | 允许手动选城与自由拖拽浏览地图，全功能可用 |
| **照片库读取** | 仅在使用 `PHPicker` 选图后需要解析 EXIF 地理位置/时间时（`PHPicker` 本身无需全库权限，仅需最小按需读取） | 跳过 EXIF 自动补录，手动填写时间与门店 |
| **相机** `NSCameraUsageDescription` | 仅在打卡页用户主动点击「现场拍照」时触发 | 仍可从相册选图或纯文字打卡 |
| **实时活动（Live Activities）** | 仅在用户点击「开始 Citywalk 漫步」时启动 | 仍在 App 内保留完整漫步模式界面 |

### 6.2 个人数据自主权（Data Ownership）
- **一键本地全量备份 / 恢复（V1.0 纳入设置页）**：支持将用户的全部门店、打卡记录、标签、清单及图片打包导出为标准 `.zip`（内含 `backup.json` + `images/` 目录），并支持从备份包恢复，确保个人多年沉淀的咖啡记忆 100% 自主可控。
- **零埋点追踪**：不接入任何第三方广告归因或行为追踪 SDK，App Store 隐私营养标签可声明为最纯粹的「不收集用于追踪的数据」。
