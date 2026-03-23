import SwiftUI

struct PhoneSettingsView: View {
    @EnvironmentObject private var settings: PhoneSettingsStore
    @EnvironmentObject private var syncManager: PhoneSyncManager

    var body: some View {
        NavigationStack {
            Form {
                Section("Provider") {
                    Picker("LLM Provider", selection: $settings.provider) {
                        ForEach(Provider.allCases) { provider in
                            Text(provider.rawValue).tag(provider)
                        }
                    }
                }

                Section("Configuration") {
                    TextField("Base URL", text: $settings.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if settings.provider == .openRouter {
                        SecureField("API Key", text: $settings.apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if settings.provider == .nim {
                        SecureField("NIM API Key", text: $settings.nimAPIKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    TextField("Model", text: $settings.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Search") {
                    Picker("Search Provider", selection: $settings.searchProvider) {
                        ForEach(SearchProvider.allCases) { provider in
                            Text(provider.rawValue).tag(provider)
                        }
                    }

                    if settings.searchProvider == .searxng {
                        TextField("SearXNG Base URL", text: $settings.searchBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }

                Section {
                    Button("Save and Sync to Watch") {
                        syncManager.syncNow()
                    }
                } footer: {
                    Text(syncManager.statusText)
                }
            }
            .navigationTitle("WatchLLM")
        }
    }
}
