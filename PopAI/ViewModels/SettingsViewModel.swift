import Foundation
import SwiftUI

@MainActor
class SettingsViewModelSimplified: ObservableObject {
    // MARK: - Published Properties
    @Published var apiConfiguration = SimplifiedAPIConfigurationModel()
    @Published var modelConfiguration = ModelConfigurationModel()
    @Published var customSkills = CustomSkillsModel()
    
    // MARK: - Initialization
    init() {
        loadConfiguration()
    }
    
    // MARK: - Public Methods
    func loadConfiguration() {
        apiConfiguration.load()
        modelConfiguration.load()
        customSkills.load()
    }
    
    func saveConfiguration() {
        apiConfiguration.save()
        modelConfiguration.save()
        customSkills.save()
    }
}

@MainActor
class SimplifiedAPIConfigurationModel: ObservableObject {
    @Published var selectedProvider: AIProvider? = nil
    @Published var apiKeys: [AIProvider: [APIKeyEntry]] = [:]
    @Published var isAddingKey: Bool = false
    @Published var newKeyName: String = ""
    @Published var newKeyText: String = ""
    @Published var showSavedIndicator: Bool = false
    
    func load() {
        // Load selected provider
        let providerString = UserDefaults.standard.string(forKey: "SelectedProvider") ?? "openai"
        selectedProvider = AIProvider(rawValue: providerString)
        
        // Load API keys from keychain
        for provider in AIProvider.allCases {
            let keys = APIKeyManagerOptimized.shared.getKeys(for: provider)
            apiKeys[provider] = keys
        }
    }
    
    func save() {
        if let provider = selectedProvider {
            UserDefaults.standard.set(provider.rawValue, forKey: "SelectedProvider")
        }
    }
    
    func getKeys(for provider: AIProvider) -> [APIKeyEntry] {
        return apiKeys[provider] ?? []
    }
    
    func getActiveKeyCount(for provider: AIProvider) -> Int {
        return getKeys(for: provider).filter { $0.isActive }.count
    }
    
    func getTotalKeyCount(for provider: AIProvider) -> Int {
        return getKeys(for: provider).count
    }
    
    func startAddingKey() {
        isAddingKey = true
        newKeyName = ""
        newKeyText = ""
    }
    
    func cancelAddingKey() {
        isAddingKey = false
        newKeyName = ""
        newKeyText = ""
    }
    
    func addAPIKey(for provider: AIProvider) {
        guard !newKeyText.isEmpty else { return }
        
        let keyName = newKeyName.isEmpty ? "API Key \(getKeys(for: provider).count + 1)" : newKeyName
        APIKeyManagerOptimized.shared.addAPIKey(newKeyText, name: keyName, for: provider)
        
        // Reload keys
        let keys = APIKeyManagerOptimized.shared.getKeys(for: provider)
        apiKeys[provider] = keys
        
        // Show indicator
        showSavedIndicator = true
        
        // Clear form and hide indicator after delay
        Task {
            try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
            isAddingKey = false
            newKeyName = ""
            newKeyText = ""
            showSavedIndicator = false
        }
    }
    
    func removeAPIKey(_ keyEntry: APIKeyEntry, for provider: AIProvider) {
        APIKeyManagerOptimized.shared.removeKey(keyEntry.id, for: provider)
        let keys = APIKeyManagerOptimized.shared.getKeys(for: provider)
        apiKeys[provider] = keys
    }
    
    func toggleKeyActive(_ keyEntry: APIKeyEntry, for provider: AIProvider) {
        APIKeyManagerOptimized.shared.setKeyActive(keyEntry.id, for: provider, active: !keyEntry.isActive)
        let keys = APIKeyManagerOptimized.shared.getKeys(for: provider)
        apiKeys[provider] = keys
    }
    
    func updateAPIKey(_ keyEntry: APIKeyEntry, for provider: AIProvider) {
        APIKeyManagerOptimized.shared.updateKey(keyEntry, for: provider)
        let keys = APIKeyManagerOptimized.shared.getKeys(for: provider)
        apiKeys[provider] = keys
    }
    
    func rotateKey(for provider: AIProvider) {
        APIKeyManagerOptimized.shared.rotateKey(for: provider)
    }
}

@MainActor
class ModelConfigurationModel: ObservableObject {
    /// Selected model per provider (just one string, no custom/description logic)
    @Published var selectedModels: [AIProvider: String] = [:]
    
    // Fixed values for temperature and max tokens as requested
    let fixedTemperature: Double = 0.7
    let fixedMaxTokens: Int = 64000

    func load() {
        for provider in AIProvider.allCases {
            let key = "SelectedModel_\(provider.rawValue)"
            let saved = UserDefaults.standard.string(forKey: key)
            selectedModels[provider] = saved ?? provider.models.first ?? ""
        }
    }

    func save() {
        for (provider, model) in selectedModels {
            let key = "SelectedModel_\(provider.rawValue)"
            UserDefaults.standard.set(model, forKey: key)
        }
    }

    func getSelectedModel(for provider: AIProvider) -> String {
        selectedModels[provider] ?? provider.models.first ?? ""
    }

    func setSelectedModel(_ modelId: String, for provider: AIProvider) {
        selectedModels[provider] = modelId
        save()
    }
    
    // Always return fixed values for temperature and max tokens
    func getTemperature(for provider: AIProvider) -> Double {
        return fixedTemperature
    }
    
    func getMaxTokens(for provider: AIProvider) -> Int {
        return fixedMaxTokens
    }
}

@MainActor
class CustomSkillsModel: ObservableObject {
    @Published var skills: [Skill] = []
    @Published var newSkillName: String = ""
    @Published var newSkillPrompt: String = ""
    
    var canAddSkill: Bool {
        !newSkillName.isEmpty && !newSkillPrompt.isEmpty
    }
    
    func load() {
        skills = Skill.customSkills
    }
    
    func save() {
        Skill.customSkills = skills
        if let data = try? JSONEncoder().encode(skills) {
            UserDefaults.standard.set(data, forKey: "CustomSkills")
        }
    }
    
    func addSkill() {
        guard canAddSkill else { return }
        
        let skill = Skill(
            name: newSkillName,
            systemPrompt: newSkillPrompt,
            isCustom: true
        )
        
        skills.append(skill)
        save()
        
        // Clear form
        newSkillName = ""
        newSkillPrompt = ""
    }
    
    func removeSkill(_ skill: Skill) {
        skills.removeAll { $0.id == skill.id }
        save()
    }
}
