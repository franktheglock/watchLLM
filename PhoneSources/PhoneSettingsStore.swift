import Foundation
import Combine

final class PhoneSettingsStore: ObservableObject {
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

    @Published var apiKey: String {
        didSet { persistSecret(apiKey, account: Keys.apiKey) }
    }

    @Published var nimAPIKey: String {
        didSet { persistSecret(nimAPIKey, account: Keys.nimAPIKey) }
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    private let defaults = UserDefaults.standard
    private let serviceName = Bundle.main.bundleIdentifier ?? "com.watchllm.phone"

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
        apiKey = KeychainStore.read(service: serviceName, account: Keys.apiKey)
        nimAPIKey = KeychainStore.read(service: serviceName, account: Keys.nimAPIKey)
        model = defaults.string(forKey: Keys.model) ?? initialProvider.defaultModel
    }

    var payload: SyncedSettingsPayload {
        SyncedSettingsPayload(
            provider: provider,
            baseURL: baseURL,
            model: model,
            apiKey: apiKey,
            nimAPIKey: nimAPIKey,
            searchProvider: searchProvider,
            searchBaseURL: searchBaseURL
        )
    }

    private func persistSecret(_ value: String, account: String) {
        if value.isEmpty {
            KeychainStore.delete(service: serviceName, account: account)
        } else {
            KeychainStore.save(service: serviceName, account: account, value: value)
        }
    }
}
