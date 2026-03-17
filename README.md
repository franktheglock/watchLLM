# WatchLLM

An Apple Watch app for chatting with LLMs directly from your wrist.

## Features

- **Voice input** — tap the mic and speak your prompt; transcription is handled on-device via the Speech framework
- **Streaming responses** — replies stream in token-by-token for a responsive feel
- **Tool use** — the model can call built-in tools:
  - `web_search` — searches DuckDuckGo
  - `read_url` — fetches and reads the text content of a URL
- **Multi-turn conversations** — full interaction history is maintained within a session
- **Multiple providers** — switch between OpenRouter, NVIDIA NIM, or a local LM Studio instance from Settings

## Requirements

- Xcode 15+
- watchOS 10+
- An OpenAI-compatible API key (OpenRouter, NVIDIA NIM, or a local server)

## Setup

1. Clone the repo and open `WatchLLM.xcodeproj` in Xcode.
2. Select your Apple Watch as the run destination and build.
3. On first launch, open **Settings** and configure:
   - **Provider** — choose OpenRouter, NVIDIA NIM, or LM Studio
   - **Base URL** — auto-filled based on provider; update if using a local server
   - **API Key** — your provider's API key (not required for local LM Studio)
   - **Model** — the model identifier to use

> **LM Studio users:** set the Base URL to your servers's local IP address, e.g. `http://192.168.x.x:1234/v1`, and make sure the server is running and reachable from your Watch.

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

## Providers

| Provider | Default Base URL | Notes |
|---|---|---|
| OpenRouter | `https://openrouter.ai/api/v1` | Broad model selection; requires API key |
| NVIDIA NIM | `https://integrate.api.nvidia.com/v1` | NVIDIA-hosted models; requires API key |
| LM Studio | `http://192.168.x.x:1234/v1` | Fully local; no API key needed |
