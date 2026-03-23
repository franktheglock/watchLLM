import Foundation
import WatchConnectivity

@MainActor
final class PhoneSyncManager: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var statusText = "Not synced yet"

    private let settingsStore: PhoneSettingsStore

    init(settingsStore: PhoneSettingsStore) {
        self.settingsStore = settingsStore
        super.init()
        activate()
    }

    func syncNow() {
        guard WCSession.isSupported() else {
            statusText = "WatchConnectivity unavailable"
            return
        }

        let session = WCSession.default
        guard session.activationState == .activated else {
            statusText = "Waiting for session"
            return
        }

        do {
            try session.updateApplicationContext(settingsStore.payload.dictionary)
            statusText = session.isPaired ? "Synced to watch" : "iPhone saved; pair a watch to sync"
        } catch {
            statusText = error.localizedDescription
        }
    }

    private func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            if session.isPaired && session.isWatchAppInstalled {
                statusText = "Watch available"
            }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if let error {
                statusText = error.localizedDescription
                return
            }

            if activationState == .activated {
                statusText = session.isPaired ? "Ready to sync" : "No paired watch"
            }
        }
    }
}
