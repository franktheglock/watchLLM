import Foundation
// Note: We intentionally use simple regular expressions to strip HTML to avoid external dependencies like SwiftSoup.

let sharedTools: [Tool] = [
    Tool(
        type: "function",
        function: ToolDefinition(
            name: "web_search",
            description: "Search the web for information using a search engine.",
            parameters: ToolParameters(
                type: "object",
                properties: [
                    "query": ToolProperty(
                        type: "string",
                        description: "The search query."
                    )
                ],
                required: ["query"]
            )
        )
    ),
    Tool(
        type: "function",
        function: ToolDefinition(
            name: "read_url",
            description: "Read the text content of a given URL.",
            parameters: ToolParameters(
                type: "object",
                properties: [
                    "url": ToolProperty(
                        type: "string",
                        description: "The URL to fetch."
                    )
                ],
                required: ["url"]
            )
        )
    )
]

class ToolManager {
    static let shared = ToolManager()
    
    func executeToolCall(_ toolCall: ToolCall) async -> String {
        print("DEBUG: executeToolCall started for \(toolCall.function.name)")
        do {
            let result: String
            if toolCall.function.name == "web_search" {
                guard let data = toolCall.function.arguments.data(using: .utf8),
                      let args = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let query = args["query"] as? String else {
                    return "Error: Invalid arguments for web_search"
                }
                result = try await performWebSearch(query: query)
            } else if toolCall.function.name == "read_url" {
                guard let data = toolCall.function.arguments.data(using: .utf8),
                      let args = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let urlString = args["url"] as? String else {
                    return "Error: Invalid arguments for read_url"
                }
                result = try await performReadURL(urlString: urlString)
            } else {
                result = "Error: Tool \(toolCall.function.name) not found."
            }
            print("DEBUG: executeToolCall finished successfully")
            return result
        } catch {
            print("DEBUG: executeToolCall error: \(error.localizedDescription)")
            return "Error executing tool: \(error.localizedDescription)"
        }
    }
    
    private func performWebSearch(query: String) async throws -> String {
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://html.duckduckgo.com/html/?q=\(encodedQuery)") else {
            return "Error: Invalid search query URL."
        }
        
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64)", forHTTPHeaderField: "User-Agent")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let htmlString = String(data: data, encoding: .utf8) else {
            return "Error: Failed to decode search results."
        }
        
        // Very basic extraction of search results text using regex
        // In a real app we would use SwiftSoup, but to keep it dependency-free we'll strip tags.
        return extractTextFromHTML(htmlString).prefixString(4000)
    }
    
    private func performReadURL(urlString: String) async throws -> String {
        print("DEBUG: performReadURL starting for \(urlString)")
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            print("DEBUG: performReadURL failed - invalid URL")
            return "Error: Invalid URL string: \(urlString)"
        }
        
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Apple Watch; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10 // Slightly shorter 10 sec timeout
        
        print("DEBUG: performReadURL initiating URLSession request")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            print("DEBUG: performReadURL received response")
            
            if let httpUrlResponse = response as? HTTPURLResponse, httpUrlResponse.statusCode != 200 {
                print("DEBUG: performReadURL HTTP Error \(httpUrlResponse.statusCode)")
                return "Error: Received HTTP \(httpUrlResponse.statusCode) from server."
            }
            
            guard let rawString = String(data: data, encoding: .utf8) else {
                print("DEBUG: performReadURL decoding failed")
                return "Error: Failed to decode URL content (not UTF-8)."
            }
            
            let cleaned = extractTextFromHTML(rawString)
            if cleaned.isEmpty {
                print("DEBUG: performReadURL cleaned content is empty")
                return "Error: URL loaded but it was empty after cleaning HTML tags."
            }
            
            print("DEBUG: performReadURL success - returning cleaned content")
            return cleaned.prefixString(3500) // Even smaller to be safe
        } catch {
            print("DEBUG: performReadURL session error: \(error.localizedDescription)")
            throw error
        }
    }
    
    private func extractTextFromHTML(_ html: String) -> String {
        // Remove scripts and styles
        var cleaned = html.replacingOccurrences(of: "<script[^>]*>.*?</script>", with: "", options: [.regularExpression, .caseInsensitive])
        cleaned = cleaned.replacingOccurrences(of: "<style[^>]*>.*?</style>", with: "", options: [.regularExpression, .caseInsensitive])
        // Remove HTML tags
        cleaned = cleaned.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        // Decode HTML entities
        cleaned = cleaned.replacingOccurrences(of: "&nbsp;", with: " ")
        cleaned = cleaned.replacingOccurrences(of: "&amp;", with: "&")
        cleaned = cleaned.replacingOccurrences(of: "&lt;", with: "<")
        cleaned = cleaned.replacingOccurrences(of: "&gt;", with: ">")
        cleaned = cleaned.replacingOccurrences(of: "&quot;", with: "\"")
        // Trim multiple spaces and newlines
        cleaned = cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension String {
    func prefixString(_ maxLength: Int) -> String {
        if self.count <= maxLength { return self }
        let index = self.index(self.startIndex, offsetBy: maxLength)
        return String(self[..<index]) + "..."
    }
}
