import Foundation

/// Supported AI providers for the application
enum AIProvider: String, CaseIterable, Identifiable, Codable {
    case openai = "openai"
    case gemini = "gemini"
    case github = "github"
    
    var id: String { rawValue }
    
    /// Display name for the provider
    var displayName: String {
        switch self {
        case .openai:
            return "OpenAI"
        case .gemini:
            return "Google Gemini"
        case .github:
            return "GitHub Copilot"
        }
    }
    
    /// Base API URL for the provider
    var baseURL: String {
        switch self {
        case .openai:
            return "https://api.openai.com/v1/chat/completions"
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        case .github:
            return "https://api.githubcopilot.com/chat/completions"
        }
    }
    
    /// Model list (string values only) per provider, no descriptions.
    var models: [String] {
        switch self {
        case .openai:
            return ["gpt-4.1", "gpt-4o", "o3", "o4-mini", "gpt-5"]
        case .gemini:
            return ["gemini-2.5-pro", "gemini-2.5-flash", "gemini-1.5-pro", "gemini-1.5-flash"]
        case .github:
            return ["gpt-4.1", "gpt-4o", "o3", "o4-mini", "gpt-5", "gpt-5mini", "gpt-5nano"]
        }
    }
    
    /// System icon for the provider
    var systemIcon: String {
        switch self {
        case .openai:
            return "sparkles"
        case .gemini:
            return "sparkles"
        case .github:
            return "sparkles"
        }
    }
    
    /// Color associated with the provider (for UI theming)
    var accentColor: String {
        switch self {
        case .openai:
            return "#00A67E"
        case .gemini:
            return "#4285F4"
        case .github:
            return "#24292E"
        }
    }
    
    /// API key placeholder text for UI forms
    var apiKeyPlaceholder: String {
        switch self {
        case .openai:
            return "sk-..."
        case .gemini:
            return "AIza..."
        case .github:
            return "gh..."
        }
    }
}
//
//  AIProvider.swift
//  PopAI
//
//  Created by Toan on 19/8/25.
//

