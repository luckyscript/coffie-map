import SwiftData
import SwiftUI

@main
struct CoffieMapApp: App {
    @State private var appState = AppState()
    @State private var cloudSyncMonitor: CloudSyncMonitor

    private let sharedModelContainer: ModelContainer

    init() {
        // Initialize monitor FIRST so NSPersistentCloudKitContainer setup events & errors are never missed!
        let monitor = CloudSyncMonitor()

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
        var cloudInitError: String?

        if cloudKitEntitled {
            let cloudConfig = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .private(CloudSyncMonitor.containerIdentifier)
            )
            do {
                container = try ModelContainer(for: schema, configurations: [cloudConfig])
                cloudKitActive = true
            } catch {
                cloudInitError = error.localizedDescription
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

        monitor.markContainerInitialized(cloudKitActive: cloudKitActive, initError: cloudInitError)
        self._cloudSyncMonitor = State(initialValue: monitor)
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(appState)
                .environment(cloudSyncMonitor)
        }
        .modelContainer(sharedModelContainer)
    }

    /// Enables CloudKit on all signed physical-device builds (Development, TestFlight, App Store)
    /// while safely falling back to local storage on unsigned Simulator / XCTest runs.
    private static func binaryHasSignedCloudKitEntitlement() -> Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return false
        }
        #if targetEnvironment(simulator)
        guard let execURL = Bundle.main.executableURL,
              let data = try? Data(contentsOf: execURL, options: [.mappedIfSafe]),
              let marker = "com.apple.developer.icloud-services".data(using: .utf8) else {
            return false
        }
        return data.range(of: marker) != nil
        #else
        return true
        #endif
    }
}
