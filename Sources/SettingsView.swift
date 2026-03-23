import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsManager
    @EnvironmentObject var watchSyncManager: WatchSyncManager
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Form {
            Section(header: Text("Provider")) {
                Picker("LLM Provider", selection: $settings.provider) {
                    ForEach(Provider.allCases) { provider in
                        Text(provider.rawValue).tag(provider)
                    }
                }
            }

            Section(header: Text("Search")) {
                Picker("Search Provider", selection: $settings.searchProvider) {
                    ForEach(SearchProvider.allCases) { provider in
                        Text(provider.rawValue).tag(provider)
                    }
                }

                if settings.searchProvider == .searxng {
                    TextField("SearXNG Base URL", text: $settings.searchBaseURL)
                        .textContentType(.URL)
                        .disableAutocorrection(true)
                }
            }
            
            Section(header: Text("Configuration")) {
                TextField("Base URL", text: $settings.baseURL)
                    .textContentType(.URL)

                if settings.provider == .openRouter {
                    keyStatusRow(
                        title: "API Key",
                        isConfigured: settings.hasAPIKey
                    )
                }

                if settings.provider == .nim {
                    keyStatusRow(
                        title: "NIM API Key",
                        isConfigured: settings.hasNIMAPIKey
                    )
                }

                TextField("Model", text: $settings.model)
            }

            if settings.provider != .lmStudio {
                Section(footer: Text(watchSyncManager.lastSyncMessage)) {
                    Text("Use the iPhone app to enter API keys and sync them to the watch.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            
            Section {
                Button("Reset Defaults") {
                    settings.baseURL = settings.provider.defaultBaseURL
                    settings.model = settings.provider.defaultModel
                    settings.searchProvider = .duckDuckGo
                    settings.searchBaseURL = ""
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") {
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private func keyStatusRow(title: String, isConfigured: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(isConfigured ? "Saved" : "Missing")
                .foregroundStyle(isConfigured ? .green : .secondary)
        }
    }
}
