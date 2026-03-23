# WatchLLM

An Apple Watch app for chatting with LLMs directly from your wrist.

## Features

- **Voice input** — tap the mic and speak your prompt; transcription is handled on-device via the Speech framework
- **Streaming responses** — replies stream in token-by-token for a responsive feel
- **Tool use** — the model can call built-in tools:
  - `web_search` — searches DuckDuckGo
  - `web_search` can also use SearXNG when configured in Settings
  - `read_url` — fetches and reads the text content of a URL
- **Multi-turn conversations** — full interaction history is maintained within a session
- **Multiple providers** — switch between OpenRouter, NVIDIA NIM, or a local LM Studio instance from Settings
- **iPhone companion setup** — enter remote-provider API keys on the paired iPhone and sync them to the watch
- **Search provider selection** — choose DuckDuckGo or SearXNG for web search

## Requirements

- Xcode 15+
- watchOS 10+
- An OpenAI-compatible API key (OpenRouter, NVIDIA NIM, or a local server)

## Setup

1. Clone the repo and open `WatchLLM.xcodeproj` in Xcode.
2. Build the `WatchLLMPhone` target once if you want to manage remote-provider settings from the iPhone.
3. Select your Apple Watch as the run destination and build the `WatchLLM` target.
4. On first launch, open **Settings** and configure:
   - **Provider** — choose OpenRouter, NVIDIA NIM, or LM Studio
   - **Base URL** — auto-filled based on provider; update if using a local server
   - **API Key** — for OpenRouter and NIM, enter it in the iPhone companion app and sync it to the watch
   - **Model** — the model identifier to use
  - **Search Provider** — choose DuckDuckGo or SearXNG
  - **SearXNG Base URL** — required only when SearXNG is selected

> **LM Studio users:** local models still work directly on the watch with no API key. Set the Base URL to your Mac's local IP address, e.g. `http://192.168.x.x:1234/v1`, and make sure the server is running and reachable from your Watch.

## Project Structure

| File | Description |
|---|---|
| `ChatApp.swift` | App entry point |
| `ContentView.swift` | Root view |
| `ChatView.swift` | Main chat UI with idle / listening / responding states |
| `LLMClient.swift` | OpenAI-compatible API client (streaming + non-streaming) |
| `ToolManager.swift` | Tool definitions and execution (`web_search`, `read_url`) |
| `SettingsManager.swift` | Persisted settings (provider, URL, key, model) |
| `SettingsView.swift` | Settings form UI |
| `Models.swift` | Codable model types for API requests/responses |
| `ConfigurationModels.swift` | Shared provider/search enums and sync payload |
| `KeychainStore.swift` | Keychain-backed secret storage |
| `WatchSyncManager.swift` | Receives synced settings from the iPhone companion app |
| `PhoneSources/*` | iPhone companion app for entering and syncing remote-provider settings |

## Providers

| Provider | Default Base URL | Notes |
|---|---|---|
| OpenRouter | `https://openrouter.ai/api/v1` | Broad model selection; requires API key |
| NVIDIA NIM | `https://integrate.api.nvidia.com/v1` | NVIDIA-hosted models; requires API key |
| LM Studio | `http://192.168.x.x:1234/v1` | Fully local; no API key needed |

## Search

The built-in `web_search` tool defaults to DuckDuckGo HTML search. If you want to use SearXNG instead, set the search provider in Settings and enter the base URL for your instance.
