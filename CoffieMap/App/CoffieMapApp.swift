import SwiftData
import SwiftUI

@main
struct CoffieMapApp: App {
    @State private var appState = AppState()
    @State private var cloudSyncMonitor: CloudSyncMonitor

    private let sharedModelContainer: ModelContainer

    init() {
        let schema = Schema([
            CafeSpot.self,
            CafeTag.self,
            CheckInRecord.self,
            DrinkEntry.self,
            CheckInPhoto.self,
            CafeList.self,
            CafeListItem.self,
            CitywalkRoute.self,
            CitywalkStop.self,
            AchievementState.self
        ])

        let cloudKitEntitled = Self.binaryHasSignedCloudKitEntitlement()
        var container: ModelContainer?
        var cloudKitActive = false

        if cloudKitEntitled {
            let cloudConfig = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .automatic
            )
            if let cloudContainer = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
                container = cloudContainer
                cloudKitActive = true
            }
        }

        if container == nil {
            let localConfig = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            if let localContainer = try? ModelContainer(for: schema, configurations: [localConfig]) {
                container = localContainer
            }
        }

        if let resolved = container {
            self.sharedModelContainer = resolved
        } else {
            let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            do {
                self.sharedModelContainer = try ModelContainer(for: schema, configurations: [fallback])
            } catch {
                fatalError("Unable to initialize SwiftData ModelContainer: \(error)")
            }
        }

        self._cloudSyncMonitor = State(initialValue: CloudSyncMonitor(isCloudKitContainerActive: cloudKitActive))
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(appState)
                .environment(cloudSyncMonitor)
        }
        .modelContainer(sharedModelContainer)
    }

    /// Detects whether Xcode signed the iCloud CloudKit entitlement into the running app binary
    /// so unsigned CI/Simulator runs fall back safely while signed Developer builds auto-enable CloudKit.
    private static func binaryHasSignedCloudKitEntitlement() -> Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return false
        }
        guard let execURL = Bundle.main.executableURL,
              let data = try? Data(contentsOf: execURL, options: [.mappedIfSafe]),
              let marker = "com.apple.developer.icloud-services".data(using: .utf8) else {
            return false
        }
        return data.range(of: marker) != nil
    }
}
