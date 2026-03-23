import Foundation

struct ChatRequest: Codable {
    let model: String
    let messages: [ChatMessage]
    var tools: [Tool]? = nil
    var toolChoice: String? = nil
    var stream: Bool? = nil
    var responseFormat: ResponseFormat? = nil
    var reasoning: ReasoningConfig? = nil
    var chatTemplateKwargs: ChatTemplateKwargs? = nil
    var thinking: ThinkingConfig? = nil
    
    enum CodingKeys: String, CodingKey {
        case model, messages, tools, stream, reasoning, thinking
        case toolChoice = "tool_choice"
        case responseFormat = "response_format"
        case chatTemplateKwargs = "chat_template_kwargs"
    }
}

struct ReasoningConfig: Codable {
    var enabled: Bool? = nil
    var effort: String? = nil
    var maxTokens: Int? = nil
    var exclude: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case enabled, effort, exclude
        case maxTokens = "max_tokens"
    }
}

struct ChatTemplateKwargs: Codable {
    var enableThinking: Bool? = nil
    var lowEffort: Bool? = nil
    var forceNonemptyContent: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case enableThinking = "enable_thinking"
        case lowEffort = "low_effort"
        case forceNonemptyContent = "force_nonempty_content"
    }
}

struct ThinkingConfig: Codable {
    let type: String
}

struct ResponseFormat: Codable {
    let type: String
    var jsonSchema: JSONSchemaDefinition? = nil
    
    enum CodingKeys: String, CodingKey {
        case type
        case jsonSchema = "json_schema"
    }
}

struct JSONSchemaDefinition: Codable {
    let name: String
    let schema: JSONSchema
    var strict: Bool? = nil
}

struct JSONSchema: Codable {
    let type: String
    var properties: [String: JSONSchemaProperty]? = nil
    var required: [String]? = nil
    var additionalProperties: Bool? = nil
}

struct JSONSchemaProperty: Codable {
    let type: String
    var description: String? = nil
    var items: JSONSchemaItems? = nil
}

struct JSONSchemaItems: Codable {
    let type: String
}

struct ChatMessage: Codable, Equatable {
    let role: String
    var content: String?
    var reasoning: String?
    var reasoningContent: String?
    var reasoningDetails: [ReasoningDetail]?
    var toolCalls: [ToolCall]?
    var toolCallId: String?
    
    enum CodingKeys: String, CodingKey {
        case role, content, reasoning
        case reasoningContent = "reasoning_content"
        case reasoningDetails = "reasoning_details"
        case toolCalls = "tool_calls"
        case toolCallId = "tool_call_id"
    }
}

struct ReasoningDetail: Codable, Equatable {
    let type: String?
    let text: String?
    let summary: String?
    let data: String?
    let id: String?
    let format: String?
    let index: Int?
    let signature: String?
}

struct ToolCall: Codable, Equatable {
    let id: String
    let type: String
    let function: ToolFunction
}

struct ToolFunction: Codable, Equatable {
    let name: String
    let arguments: String // JSON string
}

struct Tool: Codable {
    let type: String
    let function: ToolDefinition
}

struct ToolDefinition: Codable {
    let name: String
    let description: String
    let parameters: ToolParameters
}

struct ToolParameters: Codable {
    let type: String
    let properties: [String: ToolProperty]
    let required: [String]
}

struct ToolProperty: Codable {
    let type: String
    let description: String
}

struct ChatResponse: Codable {
    let choices: [Choice]
}

struct Choice: Codable {
    let message: ChatMessage
    let finishReason: String?
    
    enum CodingKeys: String, CodingKey {
        case message
        case finishReason = "finish_reason"
    }
}

struct ChatStreamResponse: Codable {
    let choices: [StreamChoice]
}

struct StreamChoice: Codable {
    let delta: StreamDelta
    let finishReason: String?

    enum CodingKeys: String, CodingKey {
        case delta
        case finishReason = "finish_reason"
    }
}

struct StreamDelta: Codable {
    let role: String?
    let content: String?
    let reasoning: String?
    let reasoningContent: String?
    let reasoningDetails: [ReasoningDetail]?
    let toolCalls: [StreamToolCall]?

    enum CodingKeys: String, CodingKey {
        case role, content, reasoning
        case reasoningContent = "reasoning_content"
        case reasoningDetails = "reasoning_details"
        case toolCalls = "tool_calls"
    }
}

struct StreamToolCall: Codable {
    let index: Int?
    let id: String?
    let type: String?
    let function: StreamToolFunction?
}

struct StreamToolFunction: Codable {
    let name: String?
    let arguments: String?
}
