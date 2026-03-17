import Foundation

class LLMClient {
    let settings: SettingsManager
    
    init(settings: SettingsManager) {
        self.settings = settings
    }
    
    private func messagesWithWatchSystemPrompt(_ messages: [ChatMessage]) -> [ChatMessage] {
        var updatedMessages = messages
        if !updatedMessages.contains(where: { $0.role == "system" }) {
            let systemMsg = ChatMessage(
                role: "system",
                content: "You are an AI assistant running on an Apple Watch. Be concise. Avoid large Markdown tables and complex formatting. Use simple bulleted lists. Your responses should be optimized for a small screen."
            )
            updatedMessages.insert(systemMsg, at: 0)
        }
        return updatedMessages
    }

    func sendMessage(messages: [ChatMessage], includeTools: Bool = true) async throws -> ChatMessage {
        guard let url = URL(string: "\(settings.baseURL)/chat/completions") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        if !settings.apiKey.isEmpty {
            request.setValue("Bearer \(settings.apiKey)", forHTTPHeaderField: "Authorization")
        }
        // Essential for OpenRouter metrics mapping
        request.setValue("WatchLLM", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("WatchLLM", forHTTPHeaderField: "X-Title")
        
        let chatRequest = ChatRequest(
            model: settings.model,
            messages: messagesWithWatchSystemPrompt(messages),
            tools: includeTools ? sharedTools : nil,
            toolChoice: includeTools ? "auto" : nil,
            stream: nil
        )
        
        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(chatRequest)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        
        if httpResponse.statusCode != 200 {
            let errorString = String(data: data, encoding: .utf8) ?? "Unknown Error"
            print("API Error: \(errorString)")
            throw NSError(domain: "LLMClient", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: errorString])
        }
        
        let decoder = JSONDecoder()
        let chatResponse = try decoder.decode(ChatResponse.self, from: data)
        guard let choice = chatResponse.choices.first else {
            throw NSError(domain: "LLMClient", code: 0, userInfo: [NSLocalizedDescriptionKey: "No choices in response"])
        }
        
        return choice.message
    }

    func streamMessage(messages: [ChatMessage], onDelta: @escaping @Sendable (String) -> Void) async throws -> ChatMessage {
        guard let url = URL(string: "\(settings.baseURL)/chat/completions") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        if !settings.apiKey.isEmpty {
            request.setValue("Bearer \(settings.apiKey)", forHTTPHeaderField: "Authorization")
        }

        request.setValue("WatchLLM", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("WatchLLM", forHTTPHeaderField: "X-Title")

        let chatRequest = ChatRequest(
            model: settings.model,
            messages: messagesWithWatchSystemPrompt(messages),
            tools: sharedTools,
            toolChoice: "auto",
            stream: true
        )

        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(chatRequest)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        if httpResponse.statusCode != 200 {
            var errorBody = ""
            for try await line in bytes.lines {
                errorBody += line
            }
            throw NSError(domain: "LLMClient", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: errorBody.isEmpty ? "Streaming request failed" : errorBody])
        }

        let decoder = JSONDecoder()
        var fullText = ""
        var toolCalls: [Int: (id: String, name: String, args: String)] = [:]

        for try await line in bytes.lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.hasPrefix("data:") else { continue }

            let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" {
                break
            }

            guard let data = payload.data(using: .utf8),
                  let chunk = try? decoder.decode(ChatStreamResponse.self, from: data),
                  let choice = chunk.choices.first else {
                continue
            }

            if let piece = choice.delta.content, !piece.isEmpty {
                fullText += piece
                print("Text Delta: \(piece)") // DEBUG
                onDelta(piece)
            }

            if let deltaToolCalls = choice.delta.toolCalls {
                for tc in deltaToolCalls {
                    guard let index = tc.index else { continue }
                    var current = toolCalls[index] ?? (id: "", name: "", args: "")
                    if let id = tc.id { 
                        current.id += id 
                        print("Tool Call ID Delta: \(id)") // DEBUG
                    }
                    if let name = tc.function?.name { 
                        current.name += name 
                        print("Tool Call Name Delta: \(name)") // DEBUG
                    }
                    if let args = tc.function?.arguments { 
                        current.args += args 
                        print("Tool Call Args Delta: \(args)") // DEBUG
                    }
                    toolCalls[index] = current
                }
            }
        }

        print("--- Stream Finished ---")
        print("Final Full Text: \(fullText)")
        print("Final Tool Calls: \(toolCalls)")

        // Build final tool calls array from accumulated deltas
        let finalToolCalls: [ToolCall] = toolCalls
            .sorted { $0.key < $1.key }
            .compactMap { (_, val) -> ToolCall? in
                guard !val.id.isEmpty, !val.name.isEmpty else { return nil }
                return ToolCall(
                    id: val.id,
                    type: "function",
                    function: ToolFunction(name: val.name, arguments: val.args)
                )
            }

        return ChatMessage(
            role: "assistant",
            content: fullText.isEmpty ? nil : fullText,
            toolCalls: finalToolCalls.isEmpty ? nil : finalToolCalls
        )
    }
}
