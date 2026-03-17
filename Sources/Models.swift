import Foundation

struct ChatRequest: Codable {
    let model: String
    let messages: [ChatMessage]
    var tools: [Tool]? = nil
    var toolChoice: String? = nil
    var stream: Bool? = nil
    
    enum CodingKeys: String, CodingKey {
        case model, messages, tools, stream
        case toolChoice = "tool_choice"
    }
}

struct ChatMessage: Codable, Equatable {
    let role: String
    var content: String?
    var toolCalls: [ToolCall]?
    var toolCallId: String?
    
    enum CodingKeys: String, CodingKey {
        case role, content
        case toolCalls = "tool_calls"
        case toolCallId = "tool_call_id"
    }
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
    let toolCalls: [StreamToolCall]?

    enum CodingKeys: String, CodingKey {
        case role, content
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
