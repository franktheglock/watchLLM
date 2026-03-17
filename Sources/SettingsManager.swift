import Foundation
import Combine

enum Provider: String, CaseIterable, Identifiable {
    case openRouter = "OpenRouter"
    case nim = "NVIDIA NIM"
    case lmStudio = "LM Studio"
    
    var id: String { self.rawValue }
    
    var defaultBaseURL: String {
        switch self {
        case .openRouter: return "https://openrouter.ai/api/v1"
        case .nim: return "https://integrate.api.nvidia.com/v1"
        case .lmStudio: return "http://192.168.1.128:1234/v1" // Users will likely change this to their machine's local IP (e.g., http://192.168.x.x:1234/v1)
        }
    }
    
    var defaultModel: String {
        switch self {
        case .openRouter: return "nvidia/nemotron-3-super-120b-a12b:free"
        case .nim: return "meta/llama3-70b-instruct"
        case .lmStudio: return "local-model"
        }
    }
}

class SettingsManager: ObservableObject {
    @Published var provider: Provider {
        didSet {
            UserDefaults.standard.set(provider.rawValue, forKey: "provider")
            // Automatically update base URL and model if switching providers and they are not set manually
            if baseURL.isEmpty || true {
                baseURL = provider.defaultBaseURL
            }
            if model.isEmpty || true {
                model = provider.defaultModel
            }
        }
    }
    
    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: "baseURL") }
    }
    
    @Published var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "apiKey") }
    }
    
    @Published var model: String {
        didSet { UserDefaults.standard.set(model, forKey: "model") }
    }
    
    init() {
        let savedProviderRaw = UserDefaults.standard.string(forKey: "provider") ?? Provider.openRouter.rawValue
        let initialProvider = Provider(rawValue: savedProviderRaw) ?? .openRouter
        self.provider = initialProvider
        
        self.baseURL = UserDefaults.standard.string(forKey: "baseURL") ?? initialProvider.defaultBaseURL
        self.apiKey = UserDefaults.standard.string(forKey: "apiKey") ?? ""
        self.model = UserDefaults.standard.string(forKey: "model") ?? initialProvider.defaultModel
    }
}
