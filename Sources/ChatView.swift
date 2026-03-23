import SwiftUI
#if canImport(Speech) && canImport(AVFoundation)
import Speech
import AVFoundation
#else
import WatchKit
#endif

// MARK: - App state

private enum AppState {
    case idle
    case listening
    case responding
}

// MARK: - ChatView

struct ChatView: View {
    @EnvironmentObject var settings: SettingsManager
    @StateObject private var voiceInput = VoiceInputManager()
    @State private var appState: AppState = .idle
    @State private var lastPrompt = ""
    @State private var responseText = ""
    @State private var suggestedQuestions: [String] = []
    @State private var showingSettings = false
    @State private var toolStatus: String? = nil
    @State private var streamTask: Task<Void, Never>? = nil
    @State private var interactionHistory: [ChatMessage] = []

    var body: some View {
        ZStack {
            switch appState {
            case .idle:
                IdleView(onMic: handleMicTapped, onSettings: { showingSettings = true })
            case .listening:
                ListeningView(transcript: voiceInput.transcript, onStop: handleStopListening)
            case .responding:
                RespondingView(
                    prompt: lastPrompt,
                    text: responseText,
                    status: toolStatus,
                    history: interactionHistory,
                    isStreaming: streamTask != nil,
                    suggestedQuestions: suggestedQuestions,
                    onMic: { 
                        streamTask?.cancel()
                        streamTask = nil
                        handleMicTapped() 
                    },
                    onNewChat: {
                        streamTask?.cancel()
                        streamTask = nil
                        interactionHistory = []
                        lastPrompt = ""
                        responseText = ""
                        suggestedQuestions = []
                        appState = .idle
                    },
                    onSuggestedQuestion: { q in
                        sendPrompt(q)
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showingSettings) {
            NavigationStack { SettingsView() }
        }
        .onChange(of: voiceInput.errorMessage) { msg in
            if msg != nil { appState = .idle }
        }
    }

    // MARK: - Actions

    private func handleMicTapped() {
        #if canImport(Speech) && canImport(AVFoundation)
        appState = .listening
        voiceInput.startListening()
        #else
        guard let controller = WKExtension.shared().visibleInterfaceController else { return }
        controller.presentTextInputController(withSuggestions: nil, allowedInputMode: .plain) { results in
            guard let firstResult = results?.first else { return }
            let text: String?
            if let s = firstResult as? String { text = s }
            else if let arr = firstResult as? [String] { text = arr.first }
            else { text = nil }
            if let t = text { sendPrompt(t) }
        }
        #endif
    }

    private func handleStopListening() {
        #if canImport(Speech) && canImport(AVFoundation)
        let text = voiceInput.stopListening()
        sendPrompt(text)
        #endif
    }

    private func sendPrompt(_ text: String) {
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { appState = .idle; return }
        lastPrompt = prompt
        responseText = ""
        suggestedQuestions = []
        appState = .responding
        streamTask?.cancel()
        let newTask = Task { await streamResponse(for: prompt) }
        streamTask = newTask
    }

    private func streamResponse(for prompt: String) async {
        let client = LLMClient(settings: settings)
        var history = interactionHistory
        history.append(ChatMessage(role: "user", content: prompt))
        
        Task { @MainActor in self.interactionHistory = history }

        do {
            let message = try await streamAssistantTurn(with: client, messages: history)
            history.append(message)
            Task { @MainActor in self.interactionHistory = history }

            // Handle tool calls, allowing unlimited chaining until no more tools are requested.
            var pendingToolCalls = message.toolCalls ?? []

            while !pendingToolCalls.isEmpty {
                print("DEBUG: Processing \(pendingToolCalls.count) tool calls")

                for toolCall in pendingToolCalls {
                    let displayStatus = toolStatusText(for: toolCall)

                    Task { @MainActor in
                        self.toolStatus = displayStatus
                        self.responseText = ""
                    }

                    print("DEBUG: Executing \(toolCall.function.name) with \(toolCall.function.arguments)")
                    let result = await runToolCall(toolCall, timeoutNanoseconds: 12_000_000_000)

                    print("DEBUG: Tool Result: \(result.prefix(100))...")
                    history.append(ChatMessage(role: "tool", content: result, toolCallId: toolCall.id))
                    Task { @MainActor in self.interactionHistory = history }
                }

                print("DEBUG: Requesting follow-up response after tools")
                Task { @MainActor in
                    self.toolStatus = nil
                    self.responseText = ""
                }

                let followUp = try await streamAssistantTurn(with: client, messages: history)
                history.append(followUp)
                Task { @MainActor in 
                    self.interactionHistory = history
                    self.responseText = ""
                }

                pendingToolCalls = followUp.toolCalls ?? []
            }
            
            Task { @MainActor in self.toolStatus = "Thinking of follow-ups..." }
            let questions = await client.fetchSuggestedQuestions(history: history)
            Task { @MainActor in self.suggestedQuestions = questions }
        } catch {
            responseText = friendlyError(error)
        }

        Task { @MainActor in 
            self.toolStatus = nil
            self.streamTask = nil
        }
    }

    private func streamAssistantTurn(with client: LLMClient, messages: [ChatMessage]) async throws -> ChatMessage {
        var buffer = ""
        var lastUpdate = Date()

        let message = try await client.streamMessage(messages: messages) { delta in
            buffer += delta
            let now = Date()
            // Reduced throttle to 0.1s for more responsive UI
            if now.timeIntervalSince(lastUpdate) >= 0.1 {
                let currentBuffer = buffer
                Task { @MainActor in self.responseText = currentBuffer }
                lastUpdate = now
            }
        }

        Task { @MainActor in self.responseText = buffer }
        return message
    }

    private func toolStatusText(for toolCall: ToolCall) -> String {
        if toolCall.function.name == "web_search" {
            if let data = toolCall.function.arguments.data(using: .utf8),
               let args = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let query = args["query"] as? String,
               !query.isEmpty {
                return "Searching \(query)"
            }
            return "Searching"
        }

        if toolCall.function.name == "read_url" {
            if let data = toolCall.function.arguments.data(using: .utf8),
               let args = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let urlStr = args["url"] as? String,
               let url = URL(string: urlStr),
               let host = url.host {
                return "Reading \(host)"
            }
            return "Reading"
        }

        return "Running tool"
    }

    private func runToolCall(_ toolCall: ToolCall, timeoutNanoseconds: UInt64) async -> String {
        await withTaskGroup(of: String.self) { group in
            group.addTask {
                await ToolManager.shared.executeToolCall(toolCall, settings: self.settings)
            }

            group.addTask {
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                return "Error: Tool execution timed out."
            }

            let result = await group.next() ?? "Error: Tool execution failed."
            group.cancelAll()
            return result
        }
    }

    private func friendlyError(_ error: Error) -> String {
        let raw = (error as NSError).localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = raw.data(using: .utf8),
           let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let msg = (payload["error"] as? [String: Any])?["message"] as? String, !msg.isEmpty { return msg }
            if let msg = payload["message"] as? String, !msg.isEmpty { return msg }
        }
        if raw.contains("401") || raw.localizedCaseInsensitiveContains("unauthorized") {
            return "Authorization failed. Check your API key in Settings."
        }
        return raw.isEmpty ? "Something went wrong. Check Settings and try again." : raw
    }
}

// MARK: - State views

private struct IdleView: View {
    let onMic: () -> Void
    let onSettings: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("WatchLLM")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Button(action: onSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            Spacer()

            Button(action: onMic) {
                VStack(spacing: 10) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(.white)
                    Text("Speak")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(Color.blue)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)

            Spacer()
        }
    }
}

private struct ListeningView: View {
    let transcript: String
    let onStop: () -> Void

    @State private var pulse = false

    var body: some View {
        VStack(spacing: 12) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.25))
                    .frame(width: 72, height: 72)
                    .scaleEffect(pulse ? 1.18 : 1.0)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)

                Image(systemName: "waveform")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.white)
            }
            .onAppear { pulse = true }

            Text(transcript.isEmpty ? "Listening…" : transcript)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)

            Spacer()

            Button(action: onStop) {
                Text("Send")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Color.blue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }
}

private struct RespondingView: View {
    let prompt: String
    let text: String
    let status: String?
    let history: [ChatMessage]
    let isStreaming: Bool
    let suggestedQuestions: [String]
    let onMic: () -> Void
    let onNewChat: () -> Void
    let onSuggestedQuestion: (String) -> Void

    var body: some View {
        let parsed = ParsedContent(text)
        let reasoningPreview = rollingReasoningPreview(from: parsed.thinking)
        
        // Show reasoning if there's thinking but no visible text yet, OR if we have a status
        let showReasoning = !reasoningPreview.isEmpty && parsed.visible.isEmpty
        let isActuallyStreaming = !parsed.visible.isEmpty || !parsed.thinking.isEmpty

        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                // SCROLLABLE RESPONSE
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(history.indices, id: \.self) { i in
                            let msg = history[i]
                            if msg.role == "user" {
                                Text(msg.content ?? "")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.blue.opacity(0.8))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    .padding(.top, i == 0 ? 8 : 4)
                            } else if msg.role == "assistant", let content = msg.content {
                                let msgParsed = ParsedContent(content)
                                if !msgParsed.visible.isEmpty {
                                    MarkdownText(msgParsed.visible)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }

                        if isStreaming || !text.isEmpty || status != nil {
                            // HEADER CONTENT (Now Scrollable)
                            VStack(alignment: .leading, spacing: 4) {
                                if let status = status {
                                    HStack(spacing: 6) {
                                        Image(systemName: status.contains("Searching") ? "globe" : "magnifyingglass")
                                            .font(.system(size: 11))
                                        Text(status)
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(.blue)
                                    .frame(height: 20)
                                }

                                if showReasoning {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "brain.head.profile")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.yellow.opacity(0.9))
                                            .padding(.top, 2)

                                        Text(reasoningPreview)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.8))
                                            .lineLimit(3)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(Color.yellow.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(Color.yellow.opacity(0.2), lineWidth: 1)
                                    )
                                    .frame(minHeight: 50)
                                }
                            }
                            .padding(.bottom, 6)
                        }
                        if isStreaming || !text.isEmpty || status != nil {
                            // RESPONSE CONTENT
                            if !parsed.visible.isEmpty {
                                MarkdownText(parsed.visible)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else if !isActuallyStreaming && status == nil && isStreaming {
                                // Initial loading state
                                ProgressView()
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.top, 20)
                            }
                        }

                        if !isStreaming {
                            let events = extractHistoryEvents(from: history)
                            if !events.isEmpty {
                                HistoryAccordion(events: events)
                            }
                            
                            if !suggestedQuestions.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(suggestedQuestions, id: \.self) { q in
                                        Button(action: { onSuggestedQuestion(q) }) {
                                            Text(q)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.9))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 10)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(Color.white.opacity(0.12))
                                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.top, 6)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 50) // Space for floating buttons
                }
            }

            // FLOATING BUTTONS
            HStack(spacing: 8) {
                Button(action: onMic) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(Color.blue)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onNewChat) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 32)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 2)
            .background(
                LinearGradient(
                    gradient: Gradient(colors: [.clear, .black.opacity(0.8), .black]),
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    private func rollingReasoningPreview(from text: String) -> String {
        let flattened = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard flattened.count > 150 else { return flattened }
        let start = flattened.index(flattened.endIndex, offsetBy: -150)
        return String(flattened[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct MarkdownText: View {
    private let blocks: [MarkdownBlock]

    init(_ raw: String) {
        self.blocks = MarkdownBlock.parse(raw)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(level: let level, text: let text):
                    styledText(text)
                        .font(headingFont(for: level))
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                case .paragraph(let text):
                    styledText(text)
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                case .blank:
                    Color.clear
                        .frame(height: 6)
                }
            }
        }
    }

    private func styledText(_ text: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }

        return Text(text)
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1:
            return .system(size: 20)
        case 2:
            return .system(size: 18)
        case 3:
            return .system(size: 17)
        default:
            return .system(size: 16)
        }
    }
}

private enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case blank

    static func parse(_ raw: String) -> [MarkdownBlock] {
        raw
            .components(separatedBy: .newlines)
            .map { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return .blank }

                let hashes = trimmed.prefix { $0 == "#" }
                if (1...6).contains(hashes.count) {
                    let remainder = trimmed.dropFirst(hashes.count)
                    if remainder.first == " " {
                        return .heading(level: hashes.count, text: String(remainder.dropFirst()))
                    }
                }

                return .paragraph(line)
            }
    }
}

struct HistoryEvent: Identifiable {
    let id = UUID()
    let type: EventType
    
    enum EventType {
        case reasoning(String)
        case toolCall(name: String, args: String, result: String?)
    }
}

private func extractHistoryEvents(from history: [ChatMessage]) -> [HistoryEvent] {
    var events: [HistoryEvent] = []
    
    let lastUserIndex = history.lastIndex(where: { $0.role == "user" }) ?? 0
    let currentTurnMessages = history.dropFirst(lastUserIndex)
    
    for message in currentTurnMessages {
        if message.role == "assistant" {
            if let content = message.content {
                let parsed = ParsedContent(content)
                if !parsed.thinking.isEmpty {
                    events.append(HistoryEvent(type: .reasoning(parsed.thinking)))
                }
            }
            if let toolCalls = message.toolCalls {
                for tc in toolCalls {
                    // Find the tool response
                    let responseMsg = history.first(where: { $0.role == "tool" && $0.toolCallId == tc.id })
                    events.append(HistoryEvent(type: .toolCall(name: tc.function.name, args: tc.function.arguments, result: responseMsg?.content)))
                }
            }
        }
    }
    return events
}

private struct HistoryAccordion: View {
    let events: [HistoryEvent]
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 14))
                    Text("History")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(.yellow.opacity(0.85))
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(Color.yellow.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(events) { event in
                        switch event.type {
                        case .reasoning(let text):
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    Image(systemName: "brain.head.profile")
                                    Text("Reasoning")
                                }
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.yellow.opacity(0.8))
                                
                                Text(text)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        case .toolCall(let name, let args, let result):
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    Image(systemName: "wrench.and.screwdriver")
                                    Text("Tool: \(name)")
                                }
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.green.opacity(0.8))
                                
                                Text(args)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.6))
                                    .fixedSize(horizontal: false, vertical: true)
                                
                                if let res = result {
                                    Text(res.count > 100 ? res.prefix(100) + "..." : res)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.gray.opacity(0.8))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        
                        if event.id != events.last?.id {
                            Divider().background(Color.white.opacity(0.1))
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(10)
        .background(Color.yellow.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct ParsedContent {
    let visible: String
    let thinking: String

    init(_ raw: String) {
        if let thinkStart = raw.range(of: "<think>") {
            if let thinkEnd = raw.range(of: "</think>", range: thinkStart.upperBound..<raw.endIndex) {
                // Completed thinking block
                let thoughts = raw[thinkStart.upperBound..<thinkEnd.lowerBound]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let remaining = raw.replacingCharacters(in: thinkStart.lowerBound..<thinkEnd.upperBound, with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                thinking = thoughts
                visible = remaining
            } else {
                // Unclosed thinking block (currently streaming thoughts)
                thinking = raw[thinkStart.upperBound..<raw.endIndex]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                visible = ""
            }
        } else {
            // No thinking block
            thinking = ""
            visible = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

#if canImport(Speech) && canImport(AVFoundation)
@MainActor
final class VoiceInputManager: ObservableObject {
    @Published var isListening = false
    @Published var transcript = ""
    @Published var errorMessage: String?

    private let recognizer = SFSpeechRecognizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    func startListening() {
        errorMessage = nil
        transcript = ""

        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognition is unavailable right now."
            return
        }

        Task {
            let speechStatus = await SFSpeechRecognizer.requestAuthorization()
            let micStatus = await AVAudioSession.sharedInstance().requestRecordPermission()

            guard speechStatus == .authorized else {
                errorMessage = "Speech permission is off. Enable it in Settings."
                return
            }

            guard micStatus else {
                errorMessage = "Microphone permission is off. Enable it in Settings."
                return
            }

            do {
                try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers])
                try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)

                let request = SFSpeechAudioBufferRecognitionRequest()
                request.shouldReportPartialResults = true

                recognitionRequest = request

                let inputNode = audioEngine.inputNode
                inputNode.removeTap(onBus: 0)

                let inputFormat = inputNode.outputFormat(forBus: 0)
                inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
                    self?.recognitionRequest?.append(buffer)
                }

                audioEngine.prepare()
                try audioEngine.start()
                isListening = true

                recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                    guard let self else { return }

                    if let result {
                        Task { @MainActor in
                            self.transcript = result.bestTranscription.formattedString
                        }
                    }

                    if error != nil {
                        Task { @MainActor in
                            _ = self.stopListening()
                        }
                    }
                }
            } catch {
                errorMessage = "Could not start listening."
                cleanup()
            }
        }
    }

    func stopListening() -> String {
        let finalText = transcript
        cleanup()
        return finalText
    }

    private func cleanup() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)

        recognitionRequest?.endAudio()
        recognitionTask?.cancel()

        recognitionRequest = nil
        recognitionTask = nil
        isListening = false

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#else
@MainActor
final class VoiceInputManager: ObservableObject {
    @Published var isListening = false
    @Published var transcript = ""
    @Published var errorMessage: String?

    func startListening() {}

    func stopListening() -> String {
        ""
    }
}
#endif
