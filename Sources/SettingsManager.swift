import Foundation
import Combine

final class SettingsManager: ObservableObject {
    @Published var provider: Provider {
        didSet {
            defaults.set(provider.rawValue, forKey: Keys.provider)
            baseURL = provider.defaultBaseURL
            model = provider.defaultModel
        }
    }

    @Published var searchProvider: SearchProvider {
        didSet { defaults.set(searchProvider.rawValue, forKey: Keys.searchProvider) }
    }

    @Published var baseURL: String {
        didSet { defaults.set(baseURL, forKey: Keys.baseURL) }
    }

    @Published var searchBaseURL: String {
        didSet { defaults.set(searchBaseURL, forKey: Keys.searchBaseURL) }
    }

    @Published private(set) var apiKey: String
    @Published private(set) var nimAPIKey: String

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    private let defaults = UserDefaults.standard
    private let serviceName = Bundle.main.bundleIdentifier ?? "com.watchllm.shared"

    private enum Keys {
        static let provider = "provider"
        static let searchProvider = "searchProvider"
        static let baseURL = "baseURL"
        static let searchBaseURL = "searchBaseURL"
        static let model = "model"
        static let apiKey = "apiKey"
        static let nimAPIKey = "nimAPIKey"
    }

    init() {
        let savedProviderRaw = defaults.string(forKey: Keys.provider) ?? Provider.openRouter.rawValue
        let initialProvider = Provider(rawValue: savedProviderRaw) ?? .openRouter
        provider = initialProvider

        let savedSearchProviderRaw = defaults.string(forKey: Keys.searchProvider) ?? SearchProvider.duckDuckGo.rawValue
        searchProvider = SearchProvider(rawValue: savedSearchProviderRaw) ?? .duckDuckGo

        baseURL = defaults.string(forKey: Keys.baseURL) ?? initialProvider.defaultBaseURL
        searchBaseURL = defaults.string(forKey: Keys.searchBaseURL) ?? ""
        model = defaults.string(forKey: Keys.model) ?? initialProvider.defaultModel
        apiKey = KeychainStore.read(service: serviceName, account: Keys.apiKey)
        nimAPIKey = KeychainStore.read(service: serviceName, account: Keys.nimAPIKey)
    }

    var hasAPIKey: Bool { !apiKey.isEmpty }
    var hasNIMAPIKey: Bool { !nimAPIKey.isEmpty }

    var activeAPIKey: String {
        switch provider {
        case .lmStudio:
            return ""
        case .nim:
            return nimAPIKey
        case .openRouter:
            return apiKey
        }
    }

    func updateAPIKey(_ value: String) {
        apiKey = value
        persistSecret(value, account: Keys.apiKey)
    }

    func updateNIMAPIKey(_ value: String) {
        nimAPIKey = value
        persistSecret(value, account: Keys.nimAPIKey)
    }

    func applySyncedSettings(_ payload: SyncedSettingsPayload) {
        provider = payload.provider
        baseURL = payload.baseURL
        model = payload.model
        searchProvider = payload.searchProvider
        searchBaseURL = payload.searchBaseURL
        updateAPIKey(payload.apiKey)
        updateNIMAPIKey(payload.nimAPIKey)
    }

    private func persistSecret(_ value: String, account: String) {
        if value.isEmpty {
            KeychainStore.delete(service: serviceName, account: account)
        } else {
            KeychainStore.save(service: serviceName, account: account, value: value)
        }
    }
}
