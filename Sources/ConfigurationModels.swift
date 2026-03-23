import Foundation

enum Provider: String, CaseIterable, Identifiable {
    case openRouter = "OpenRouter"
    case nim = "NVIDIA NIM"
    case lmStudio = "LM Studio"

    var id: String { rawValue }

    var defaultBaseURL: String {
        switch self {
        case .openRouter:
            return "https://openrouter.ai/api/v1"
        case .nim:
            return "https://integrate.api.nvidia.com/v1"
        case .lmStudio:
            return "http://192.168.1.128:1234/v1"
        }
    }

    var defaultModel: String {
        switch self {
        case .openRouter:
            return "nvidia/nemotron-3-super-120b-a12b:free"
        case .nim:
            return "meta/llama3-70b-instruct"
        case .lmStudio:
            return "local-model"
        }
    }
}

enum SearchProvider: String, CaseIterable, Identifiable {
    case duckDuckGo = "DuckDuckGo"
    case searxng = "SearXNG"

    var id: String { rawValue }
}

struct SyncedSettingsPayload {
    let provider: Provider
    let baseURL: String
    let model: String
    let apiKey: String
    let nimAPIKey: String
    let searchProvider: SearchProvider
    let searchBaseURL: String

    private enum Keys {
        static let provider = "provider"
        static let baseURL = "baseURL"
        static let model = "model"
        static let apiKey = "apiKey"
        static let nimAPIKey = "nimAPIKey"
        static let searchProvider = "searchProvider"
        static let searchBaseURL = "searchBaseURL"
    }

    var dictionary: [String: Any] {
        [
            Keys.provider: provider.rawValue,
            Keys.baseURL: baseURL,
            Keys.model: model,
            Keys.apiKey: apiKey,
            Keys.nimAPIKey: nimAPIKey,
            Keys.searchProvider: searchProvider.rawValue,
            Keys.searchBaseURL: searchBaseURL
        ]
    }

    init(
        provider: Provider,
        baseURL: String,
        model: String,
        apiKey: String,
        nimAPIKey: String,
        searchProvider: SearchProvider,
        searchBaseURL: String
    ) {
        self.provider = provider
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
        self.nimAPIKey = nimAPIKey
        self.searchProvider = searchProvider
        self.searchBaseURL = searchBaseURL
    }

    init?(dictionary: [String: Any]) {
        guard
            let providerRawValue = dictionary[Keys.provider] as? String,
            let provider = Provider(rawValue: providerRawValue),
            let baseURL = dictionary[Keys.baseURL] as? String,
            let model = dictionary[Keys.model] as? String,
            let apiKey = dictionary[Keys.apiKey] as? String,
            let nimAPIKey = dictionary[Keys.nimAPIKey] as? String,
            let searchProviderRawValue = dictionary[Keys.searchProvider] as? String,
            let searchProvider = SearchProvider(rawValue: searchProviderRawValue),
            let searchBaseURL = dictionary[Keys.searchBaseURL] as? String
        else {
            return nil
        }

        self.init(
            provider: provider,
            baseURL: baseURL,
            model: model,
            apiKey: apiKey,
            nimAPIKey: nimAPIKey,
            searchProvider: searchProvider,
            searchBaseURL: searchBaseURL
        )
    }
}
