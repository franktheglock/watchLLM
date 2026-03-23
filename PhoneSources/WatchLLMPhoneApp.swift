import SwiftUI

@main
struct WatchLLMPhoneApp: App {
    @StateObject private var settingsStore: PhoneSettingsStore
    @StateObject private var syncManager: PhoneSyncManager

    init() {
        let settingsStore = PhoneSettingsStore()
        _settingsStore = StateObject(wrappedValue: settingsStore)
        _syncManager = StateObject(wrappedValue: PhoneSyncManager(settingsStore: settingsStore))
    }

    var body: some Scene {
        WindowGroup {
            PhoneSettingsView()
                .environmentObject(settingsStore)
                .environmentObject(syncManager)
        }
    }
}
