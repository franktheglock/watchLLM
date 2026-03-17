import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsManager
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
            
            Section(header: Text("Configuration")) {
                TextField("Base URL", text: $settings.baseURL)
                    .textContentType(.URL)
                
                SecureField("API Key", text: $settings.apiKey)
                
                TextField("Model", text: $settings.model)
            }
            
            Section {
                Button("Reset Defaults") {
                    settings.baseURL = settings.provider.defaultBaseURL
                    settings.model = settings.provider.defaultModel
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
}
