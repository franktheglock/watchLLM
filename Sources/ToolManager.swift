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
    
    func executeToolCall(_ toolCall: ToolCall, settings: SettingsManager) async -> String {
        print("DEBUG: executeToolCall started for \(toolCall.function.name)")
        do {
            let result: String
            if toolCall.function.name == "web_search" {
                guard let data = toolCall.function.arguments.data(using: .utf8),
                      let args = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let query = args["query"] as? String else {
                    return "Error: Invalid arguments for web_search"
                }
                result = try await performWebSearch(query: query, settings: settings)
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
    
    private func performWebSearch(query: String, settings: SettingsManager) async throws -> String {
        switch settings.searchProvider {
        case .duckDuckGo:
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

        case .searxng:
            let trimmedBaseURL = settings.searchBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedBaseURL.isEmpty else {
                return "Error: Set a SearXNG base URL in Settings first."
            }

            guard let url = searxngSearchURL(baseURL: trimmedBaseURL, query: query) else {
                return "Error: Invalid SearXNG base URL."
            }

            var request = URLRequest(url: url)
            request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64)", forHTTPHeaderField: "User-Agent")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                return "Error: SearXNG returned HTTP \(httpResponse.statusCode)."
            }

            let decoder = JSONDecoder()
            guard let result = try? decoder.decode(SearXNGSearchResponse.self, from: data) else {
                return "Error: Failed to decode SearXNG results."
            }

            return formatSearXNGResults(result, query: query)
        }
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

            if let httpUrlResponse = response as? HTTPURLResponse,
               let contentType = httpUrlResponse.mimeType?.lowercased(),
               !isReadableContentType(contentType) {
                print("DEBUG: performReadURL unsupported content type: \(contentType)")
                return "Error: URL returned \(contentType), not readable page content."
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
        let pageSection = extractPreferredPageSection(from: html)
        var cleaned = removingRegexMatches(in: pageSection, pattern: "<script[^>]*>.*?</script>")
        cleaned = removingRegexMatches(in: cleaned, pattern: "<style[^>]*>.*?</style>")
        cleaned = removingRegexMatches(in: cleaned, pattern: "<noscript[^>]*>.*?</noscript>")
        cleaned = removingRegexMatches(in: cleaned, pattern: "<!--.*?-->")
        cleaned = replacingRegexMatches(in: cleaned, pattern: "<[^>]+>", with: " ")
        // Decode HTML entities
        cleaned = cleaned.replacingOccurrences(of: "&nbsp;", with: " ")
        cleaned = cleaned.replacingOccurrences(of: "&amp;", with: "&")
        cleaned = cleaned.replacingOccurrences(of: "&lt;", with: "<")
        cleaned = cleaned.replacingOccurrences(of: "&gt;", with: ">")
        cleaned = cleaned.replacingOccurrences(of: "&quot;", with: "\"")
        // Trim multiple spaces and newlines
        cleaned = replacingRegexMatches(in: cleaned, pattern: "\\s+", with: " ")
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractPreferredPageSection(from html: String) -> String {
        for pattern in ["<article[^>]*>(.*?)</article>", "<main[^>]*>(.*?)</main>", "<body[^>]*>(.*?)</body>"] {
            if let match = firstCaptureGroup(in: html, pattern: pattern) {
                return match
            }
        }

        return html
    }

    private func firstCaptureGroup(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return nil
        }

        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }

        return String(text[captureRange])
    }

    private func removingRegexMatches(in text: String, pattern: String) -> String {
        replacingRegexMatches(in: text, pattern: pattern, with: "")
    }

    private func replacingRegexMatches(in text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return text
        }

        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: replacement)
    }

    private func isReadableContentType(_ contentType: String) -> Bool {
        return contentType.contains("text/html")
            || contentType.contains("application/xhtml+xml")
            || contentType.contains("text/plain")
            || contentType.contains("text/markdown")
            || contentType.contains("application/xml")
            || contentType.contains("text/xml")
    }

    private func searxngSearchURL(baseURL: String, query: String) -> URL? {
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let normalizedBaseURL: String

        if trimmedBaseURL.lowercased().hasSuffix("/search") {
            normalizedBaseURL = trimmedBaseURL
        } else {
            normalizedBaseURL = trimmedBaseURL + "/search"
        }

        var components = URLComponents(string: normalizedBaseURL)
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "format", value: "json")
        ]
        return components?.url
    }

    private func formatSearXNGResults(_ response: SearXNGSearchResponse, query: String) -> String {
        var sections: [String] = ["Search results for \(query):"]

        if let answers = response.answers, !answers.isEmpty {
            sections.append("Answers:")
            sections.append(contentsOf: answers.prefix(3).map { "- \($0)" })
        }

        if let suggestions = response.suggestions, !suggestions.isEmpty {
            sections.append("Suggestions:")
            sections.append(contentsOf: suggestions.prefix(3).map { "- \($0)" })
        }

        if let results = response.results, !results.isEmpty {
            sections.append("Results:")
            for (index, result) in results.prefix(5).enumerated() {
                var line = "\(index + 1)."
                if let title = result.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                    line += " \(title)"
                }
                if let url = result.url?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
                    line += "\n   \(url)"
                }
                if let content = result.content?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty {
                    line += "\n   \(content.prefixString(220))"
                }
                sections.append(line)
            }
        }

        if sections.count == 1 {
            return "No search results found for \(query)."
        }

        return sections.joined(separator: "\n")
    }

    private struct SearXNGSearchResponse: Codable {
        let results: [SearXNGResult]?
        let answers: [String]?
        let suggestions: [String]?
    }

    private struct SearXNGResult: Codable {
        let title: String?
        let url: String?
        let content: String?
    }
}

extension String {
    func prefixString(_ maxLength: Int) -> String {
        if self.count <= maxLength { return self }
        let index = self.index(self.startIndex, offsetBy: maxLength)
        return String(self[..<index]) + "..."
    }
}
