import Foundation
import Combine

@MainActor
class AppState: ObservableObject {
    @Published var selectedSkill: Skill = Skill.defaultSkills[0]
    @Published var inputText: String = ""
    @Published var responseText: String = ""
    @Published var isProcessing: Bool = false
    @Published var errorMessage: String?
    @Published var conversationHistory: [Message] = []
    @Published var shouldPasteResponse: Bool = false
    @Published var showCopiedIndicator: Bool = false
    @Published var isCompactTranslateMode: Bool = false  // Flag to indicate compact translate usage
    
    // Theme management
    let themeManager = ThemeManager()
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        loadCustomSkills()
    }
    
    func clearSession() {
        inputText = ""
        responseText = ""
        errorMessage = nil
        conversationHistory = []
        isProcessing = false
        shouldPasteResponse = false
    }
    
    func addToHistory(role: String, content: String) {
        conversationHistory.append(Message(role: role, content: content))
    }
    
    private func loadCustomSkills() {
        // Load custom skills from UserDefaults if available
        if let data = UserDefaults.standard.data(forKey: "CustomSkills"),
           let customSkills = try? JSONDecoder().decode([Skill].self, from: data) {
            Skill.customSkills = customSkills
        }
    }
}

struct Message: Codable {
    let role: String
    let content: String
}
//
//  AppState.swift
//  PopAI
//
//  Created by Toan on 19/8/25.
//

