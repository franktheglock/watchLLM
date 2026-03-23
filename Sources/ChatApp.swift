import SwiftUI

@main
struct ChatApp: App {
    @StateObject private var settingsManager: SettingsManager
    @StateObject private var watchSyncManager: WatchSyncManager

    init() {
        let settingsManager = SettingsManager()
        _settingsManager = StateObject(wrappedValue: settingsManager)
        _watchSyncManager = StateObject(wrappedValue: WatchSyncManager(settings: settingsManager))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settingsManager)
                .environmentObject(watchSyncManager)
        }
    }
}
