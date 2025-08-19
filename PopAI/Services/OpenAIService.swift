import Foundation
import Combine

class OpenAIService {
    static let shared = OpenAIService()
    
    private var cancellables = Set<AnyCancellable>()
    private var currentTask: Task<Void, Never>?
    
    private var currentProvider: AIProvider {
        let providerString = UserDefaults.standard.string(forKey: "SelectedProvider") ?? "openai"
        return AIProvider(rawValue: providerString) ?? .openai
    }
    
    private init() {}
    
    func cancelCurrentRequest() {
        currentTask?.cancel()
        currentTask = nil
    }
    
    func generateResponse(
        prompt: String,
        skill: Skill,
        history: [Message],
        appState: AppState
    ) async {
        // Cancel any existing request
        cancelCurrentRequest()
        
        // Create new task
        currentTask = Task { [weak self] in
            await self?.performAPICall(prompt: prompt, skill: skill, history: history, appState: appState)
        }
        
        await currentTask?.value
    }
    
    private func performAPICall(
        prompt: String,
        skill: Skill,
        history: [Message],
        appState: AppState
    ) async {
        guard let apiKey = APIKeyManagerOptimized.shared.getAPIKey(for: currentProvider) else {
            await MainActor.run {
                appState.errorMessage = "API key not configured for \(currentProvider.displayName). Please set it in Settings."
                appState.isProcessing = false
            }
            return
        }
        
        // Get model configuration from the enhanced model configuration system
        let modelConfiguration = await ModelConfigurationModel()
        await modelConfiguration.load()
        let model = await modelConfiguration.getSelectedModel(for: currentProvider)
        // Use fixed values for temperature and max tokens as requested
        let temperature = 0.7
        let maxTokens = 64000
        
        // Debug: Print the model and provider being used
        // print("🚀 Making API call to \(currentProvider.displayName) with model: \(model)")
        
        // Build messages array
        var messages: [[String: String]] = [
            ["role": "system", "content": skill.systemPrompt]
        ]
        
        // Add conversation history
        for message in history {
            messages.append(["role": message.role, "content": message.content])
        }
    
        // Add current prompt
        messages.append(["role": "user", "content": prompt])
        
        // All providers now use OpenAI-compatible API logic
        let requestBody: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": maxTokens,
            "stream": true
        ]
        
        guard let url = URL(string: currentProvider.baseURL) else {
            await MainActor.run {
                appState.errorMessage = "Invalid API URL"
                appState.isProcessing = false
            }
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
        } catch {
            await MainActor.run {
                appState.errorMessage = "Failed to encode request: \(error.localizedDescription)"
                appState.isProcessing = false
            }
            return
        }
        
        // Configure session with increased timeout for better reliability
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10.0 // 2 minute timeout for complex requests
        config.timeoutIntervalForResource = 300.0 // 5 minute resource timeout
        config.waitsForConnectivity = true // Wait for network connectivity
        let session = URLSession(configuration: config)
        
        // Make streaming API call
        do {
            // Check if task was cancelled
            if Task.isCancelled {
                await MainActor.run {
                    appState.errorMessage = "Request was cancelled"
                    appState.isProcessing = false
                }
                return
            }
            
            let (bytes, response) = try await session.bytes(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                await MainActor.run {
                    appState.errorMessage = "Invalid response from server"
                    appState.isProcessing = false
                }
                return
            }
            
            if httpResponse.statusCode == 200 {
                // Clear response text for streaming
                await MainActor.run {
                    appState.responseText = ""
                }
                
                var fullContent = ""
                var updateBuffer = ""
                var lastUpdateTime = Date()
                let updateThrottleInterval: TimeInterval = 0.05 // Update UI every 50ms for smoother streaming
                
                // Process streaming response with throttling
                for try await line in bytes.lines {
                    if Task.isCancelled {
                        break
                    }
                    
                    // Skip empty lines
                    if line.isEmpty {
                        continue
                    }
                    
                    // Check for SSE data prefix
                    if line.hasPrefix("data: ") && line.count > 6 {
                        let jsonString = String(line.dropFirst(6))
                        
                        // Check for end of stream
                        if jsonString == "[DONE]" {
                            break
                        }
                        
                        // Skip if jsonString is empty
                        if jsonString.isEmpty {
                            continue
                        }
                        
                        // Parse JSON chunk
                        if let jsonData = jsonString.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                           let choices = json["choices"] as? [[String: Any]],
                           let firstChoice = choices.first,
                           let delta = firstChoice["delta"] as? [String: Any],
                           let content = delta["content"] as? String {
                            
                            fullContent += content
                            updateBuffer += content
                            
                            // Throttle UI updates to prevent performance issues
                            let now = Date()
                            if now.timeIntervalSince(lastUpdateTime) >= updateThrottleInterval || updateBuffer.count > 50 {
                                let currentContent = fullContent
                                await MainActor.run {
                                    appState.responseText = currentContent
                                }
                                updateBuffer = ""
                                lastUpdateTime = now
                            }
                        }
                    }
                }
                
                // Final update to ensure all content is displayed
                if !updateBuffer.isEmpty || !fullContent.isEmpty {
                    let currentContent = fullContent
                    await MainActor.run {
                        appState.responseText = currentContent
                    }
                }
                
                // Finalize after streaming completes
                let finalContent = fullContent
                
                await MainActor.run {
                    appState.isProcessing = false
                    
                    // Add to conversation history
                    appState.addToHistory(role: "user", content: prompt)
                    appState.addToHistory(role: "assistant", content: finalContent)
                    
                    // Copy to clipboard behavior:
                    // 1. Always copy in compact translate mode
                    // 2. Copy in main popup only when paste was requested (Cmd+Enter)
                    if appState.isCompactTranslateMode || appState.shouldPasteResponse {
                        // Copy to clipboard
                        ClipboardManager.shared.copyToClipboard(finalContent)
                        
                        // Show copied indicator
                        appState.showCopiedIndicator = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak appState] in
                            appState?.showCopiedIndicator = false
                        }
                        
                        // Handle paste only if requested (not for compact translate)
                        if appState.shouldPasteResponse && !appState.isCompactTranslateMode {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                ClipboardManager.shared.pasteFromClipboard()
                            }
                        }
                        
                        appState.shouldPasteResponse = false
                    }
                    
                    // Clear input for next prompt
                    appState.inputText = ""
                }
            } else {
                // Handle API errors
                var errorData = Data()
                var errorMessage: String = "API Error (Status \(httpResponse.statusCode))"
                
                // Safely collect error data
                do {
                    for try await line in bytes.lines {
                        if let lineData = line.data(using: .utf8) {
                            errorData.append(lineData)
                        }
                    }
                    
                    if !errorData.isEmpty,
                       let json = try? JSONSerialization.jsonObject(with: errorData) as? [String: Any],
                       let error = json["error"] as? [String: Any],
                       let message = error["message"] as? String {
                        
                        // Enhanced error messages for common issues
                        if message.lowercased().contains("model permission") || message.lowercased().contains("permission") {
                            errorMessage = "Model '\(model)' requires permission to access. Please check:\n" +
                                         "• Your API key has access to this model\n" +
                                         "• The model ID is correct (\(model))\n" +
                                         "• Try switching to a different model in Settings"
                        } else if message.lowercased().contains("model") && message.lowercased().contains("not found") {
                            errorMessage = "Model '\(model)' not found. Please check:\n" +
                                         "• The model ID is correct\n" +
                                         "• Try selecting a different model in Settings\n" +
                                         "• Original error: \(message)"
                        } else if message.lowercased().contains("invalid_request") {
                            errorMessage = "Invalid request with model '\(model)'. \(message)"
                        } else {
                            errorMessage = message
                        }
                    }
                } catch {
                    // If we can't read the error stream, use the status code message
                    errorMessage = "API Error (Status \(httpResponse.statusCode))"
                }
                
                let finalErrorMessage = errorMessage
                await MainActor.run {
                    appState.errorMessage = finalErrorMessage
                    appState.isProcessing = false
                }
            }
        } catch {
            await MainActor.run {
                // Better error handling with specific cases
                let errorMessage: String
                
                if let urlError = error as? URLError {
                    switch urlError.code {
                    case .cancelled:
                        errorMessage = "Request was cancelled"
                    case .timedOut:
                        errorMessage = "Request timed out. Please try again."
                    case .notConnectedToInternet:
                        errorMessage = "No internet connection"
                    case .networkConnectionLost:
                        errorMessage = "Network connection lost"
                    default:
                        errorMessage = "Network error: \(urlError.localizedDescription)"
                    }
                } else if (error as NSError).domain == NSURLErrorDomain {
                    errorMessage = "Connection error. Please check your network."
                } else {
                    errorMessage = "Request failed: \(error.localizedDescription)"
                }
                
                appState.errorMessage = errorMessage
                appState.isProcessing = false
                
                // Clear the shouldPasteResponse flag on error
                appState.shouldPasteResponse = false
            }
        }
        
        // Clear the current task reference
        currentTask = nil
    }
    

}
