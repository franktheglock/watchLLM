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

    private func requestReasoningConfig() -> ReasoningConfig? {
        switch settings.provider {
        case .openRouter:
            return ReasoningConfig(enabled: true, effort: nil, maxTokens: nil, exclude: false)
        case .nim, .lmStudio:
            return nil
        }
    }

    private func requestChatTemplateKwargs() -> ChatTemplateKwargs? {
        guard settings.provider == .nim else { return nil }
        guard modelLikelySupportsNIMThinking(settings.model) else { return nil }
        return ChatTemplateKwargs(enableThinking: true, lowEffort: nil, forceNonemptyContent: true)
    }

    private func requestThinkingConfig() -> ThinkingConfig? {
        guard settings.provider == .nim else { return nil }
        let model = settings.model.lowercased()
        guard model.contains("kimi") else { return nil }
        return ThinkingConfig(type: "enabled")
    }

    private func modelLikelySupportsNIMThinking(_ model: String) -> Bool {
        let normalized = model.lowercased()
        let families = [
            "nemotron",
            "qwen",
            "qwq",
            "deepseek",
            "kimi",
            "glm",
            "mimo",
            "step"
        ]
        return families.contains { normalized.contains($0) }
    }

    private func combinedReasoningText(
        reasoning: String?,
        reasoningContent: String?,
        reasoningDetails: [ReasoningDetail]?
    ) -> String {
        if let reasoningContent, !reasoningContent.isEmpty {
            return reasoningContent.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let reasoning, !reasoning.isEmpty {
            return reasoning.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var parts: [String] = []
        if let reasoningDetails {
            for detail in reasoningDetails {
                if let text = detail.text, !text.isEmpty {
                    parts.append(text)
                } else if let summary = detail.summary, !summary.isEmpty {
                    parts.append(summary)
                }
            }
        }

        return parts
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func newReasoningSuffix(existing: String, incoming: String) -> String {
        guard !incoming.isEmpty else { return "" }
        guard !existing.isEmpty else { return incoming }
        guard incoming != existing else { return "" }

        if incoming.hasPrefix(existing) {
            return String(incoming.dropFirst(existing.count))
        }

        if existing.hasPrefix(incoming) {
            return ""
        }

        let maxOverlap = min(existing.count, incoming.count)
        for overlap in stride(from: maxOverlap, through: 1, by: -1) {
            let existingSuffix = existing.suffix(overlap)
            let incomingPrefix = incoming.prefix(overlap)
            if existingSuffix == incomingPrefix {
                return String(incoming.dropFirst(overlap))
            }
        }

        return incoming
    }

    private func embedReasoning(reasoning: String, content: String?) -> String {
        let trimmedReasoning = reasoning.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContent = content?.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedReasoning.isEmpty else { return trimmedContent ?? "" }
        guard let trimmedContent, !trimmedContent.isEmpty else {
            return "<think>\(trimmedReasoning)</think>"
        }

        return "<think>\(trimmedReasoning)</think>\n\n\(trimmedContent)"
    }

    private func messageWithEmbeddedReasoning(_ message: ChatMessage) -> ChatMessage {
        let reasoningText = combinedReasoningText(
            reasoning: message.reasoning,
            reasoningContent: message.reasoningContent,
            reasoningDetails: message.reasoningDetails
        )

        guard !reasoningText.isEmpty else { return message }

        var updated = message
        updated.content = embedReasoning(reasoning: reasoningText, content: message.content)
        return updated
    }

    func sendMessage(messages: [ChatMessage], includeTools: Bool = true, responseFormat: ResponseFormat? = nil) async throws -> ChatMessage {
        guard let url = URL(string: "\(settings.baseURL)/chat/completions") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        if !settings.activeAPIKey.isEmpty {
            request.setValue("Bearer \(settings.activeAPIKey)", forHTTPHeaderField: "Authorization")
        }
        // Essential for OpenRouter metrics mapping
        request.setValue("WatchLLM", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("WatchLLM", forHTTPHeaderField: "X-Title")
        
        let chatRequest = ChatRequest(
            model: settings.model,
            messages: messagesWithWatchSystemPrompt(messages),
            tools: includeTools ? sharedTools : nil,
            toolChoice: includeTools ? "auto" : nil,
            stream: nil,
            responseFormat: responseFormat,
            reasoning: requestReasoningConfig(),
            chatTemplateKwargs: requestChatTemplateKwargs(),
            thinking: requestThinkingConfig()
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
        
        return messageWithEmbeddedReasoning(choice.message)
    }

    func streamMessage(messages: [ChatMessage], onDelta: @escaping @Sendable (String) -> Void) async throws -> ChatMessage {
        guard let url = URL(string: "\(settings.baseURL)/chat/completions") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        if !settings.activeAPIKey.isEmpty {
            request.setValue("Bearer \(settings.activeAPIKey)", forHTTPHeaderField: "Authorization")
        }

        request.setValue("WatchLLM", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("WatchLLM", forHTTPHeaderField: "X-Title")

        let chatRequest = ChatRequest(
            model: settings.model,
            messages: messagesWithWatchSystemPrompt(messages),
            tools: sharedTools,
            toolChoice: "auto",
            stream: true,
            responseFormat: nil,
            reasoning: requestReasoningConfig(),
            chatTemplateKwargs: requestChatTemplateKwargs(),
            thinking: requestThinkingConfig()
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
        var fullReasoning = ""
        var toolCalls: [Int: (id: String, name: String, args: String)] = [:]
        var openedReasoningBlock = false
        var closedReasoningBlock = false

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
                if openedReasoningBlock && !closedReasoningBlock {
                    closedReasoningBlock = true
                    onDelta("</think>\n\n")
                }
                fullText += piece
                onDelta(piece)
            }

            let reasoningPiece = combinedReasoningText(
                reasoning: choice.delta.reasoning,
                reasoningContent: choice.delta.reasoningContent,
                reasoningDetails: choice.delta.reasoningDetails
            )
            if !reasoningPiece.isEmpty {
                let newSuffix = newReasoningSuffix(existing: fullReasoning, incoming: reasoningPiece)
                guard !newSuffix.isEmpty else { continue }
                if !openedReasoningBlock {
                    openedReasoningBlock = true
                    onDelta("<think>")
                }
                fullReasoning += newSuffix
                onDelta(newSuffix)
            }

            if let deltaToolCalls = choice.delta.toolCalls {
                for tc in deltaToolCalls {
                    guard let index = tc.index else { continue }
                    var current = toolCalls[index] ?? (id: "", name: "", args: "")
                    if let id = tc.id {
                        current.id += id
                    }
                    if let name = tc.function?.name {
                        current.name += name
                    }
                    if let args = tc.function?.arguments {
                        current.args += args
                    }
                    toolCalls[index] = current
                }
            }
        }

        if openedReasoningBlock && !closedReasoningBlock {
            onDelta("</think>")
        }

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

        let finalContent = fullReasoning.isEmpty
            ? (fullText.isEmpty ? nil : fullText)
            : embedReasoning(reasoning: fullReasoning, content: fullText.isEmpty ? nil : fullText)

        return ChatMessage(
            role: "assistant",
            content: finalContent,
            toolCalls: finalToolCalls.isEmpty ? nil : finalToolCalls
        )
    }

    func fetchSuggestedQuestions(history: [ChatMessage]) async -> [String] {
        var messages = history
        let prompt = """
        Based on the assistant's previous response, suggest exactly 3 short follow-up questions the USER could ask next to continue the conversation.
        These questions must be phrased from the USER's perspective (e.g., "Can you give me an example?", "Why did it fail?", "What else should I know?").
        Return ONLY the questions using the provided JSON schema.
        """
        messages.append(ChatMessage(role: "system", content: prompt))
        
        let schema = JSONSchema(
            type: "object",
            properties: [
                "questions": JSONSchemaProperty(
                    type: "array",
                    description: "A list of exactly 3 suggested follow-up questions the user can ask.",
                    items: JSONSchemaItems(type: "string")
                )
            ],
            required: ["questions"],
            additionalProperties: false
        )
        
        let format = ResponseFormat(
            type: "json_schema",
            jsonSchema: JSONSchemaDefinition(
                name: "suggested_questions",
                schema: schema,
                strict: true
            )
        )
        
        do {
            let response = try await sendMessage(messages: messages, includeTools: false, responseFormat: format)
            guard let content = response.content,
                  let data = content.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let questions = json["questions"] as? [String] else { return [] }
            
            return questions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3).map { $0 }
        } catch {
            print("Suggested questions error: \\(error)")
            return []
        }
    }
}
