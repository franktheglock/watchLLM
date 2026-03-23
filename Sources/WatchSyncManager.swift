import Foundation
import WatchConnectivity

@MainActor
final class WatchSyncManager: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var lastSyncMessage = "No iPhone sync yet"

    private let settings: SettingsManager

    init(settings: SettingsManager) {
        self.settings = settings
        super.init()
        activate()
    }

    private func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let payload = SyncedSettingsPayload(dictionary: applicationContext) else { return }
        Task { @MainActor in
            settings.applySyncedSettings(payload)
            lastSyncMessage = "Updated from iPhone"
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if let error {
                lastSyncMessage = error.localizedDescription
                return
            }

            if let payload = SyncedSettingsPayload(dictionary: session.receivedApplicationContext) {
                settings.applySyncedSettings(payload)
                lastSyncMessage = "Loaded iPhone settings"
            }
        }
    }
}
