import Foundation
import Security


struct APIKeyEntry: Codable, Identifiable {
    let id: UUID
    let apiKey: String
    let name: String // User-friendly name for the key
    let createdAt: Date
    let isActive: Bool
    
    init(apiKey: String, name: String = "") {
        self.id = UUID()
        self.apiKey = apiKey
        self.name = name.isEmpty ? "Key \(apiKey.suffix(8))" : name
        self.createdAt = Date()
        self.isActive = true
    }
    
    func withActiveStatus(_ active: Bool) -> APIKeyEntry {
        return APIKeyEntry(
            id: self.id,
            apiKey: self.apiKey,
            name: self.name,
            createdAt: self.createdAt,
            isActive: active
        )
    }
    
    internal init(id: UUID, apiKey: String, name: String, createdAt: Date, isActive: Bool) {
        self.id = id
        self.apiKey = apiKey
        self.name = name
        self.createdAt = createdAt
        self.isActive = isActive
    }
}

struct ProviderConfig: Codable {
    var keys: [APIKeyEntry] = []
    var currentKeyIndex: Int = 0
    var rotationStrategy: RotationStrategy = .roundRobin
    
    enum RotationStrategy: String, Codable, CaseIterable {
        case roundRobin = "round_robin"
        case random = "random"
        case preferFirst = "prefer_first"
        
        var displayName: String {
            switch self {
            case .roundRobin: return "Round Robin"
            case .random: return "Random"
            case .preferFirst: return "Prefer First"
            }
        }
    }
    
    var activeKeys: [APIKeyEntry] {
        return keys.filter { $0.isActive }
    }
    
    var hasActiveKeys: Bool {
        return !activeKeys.isEmpty
    }
    
    mutating func addKey(_ key: APIKeyEntry) {
        keys.append(key)
    }
    
    mutating func removeKey(withId id: UUID) {
        keys.removeAll { $0.id == id }
        // Reset index if needed
        if currentKeyIndex >= keys.count {
            currentKeyIndex = 0
        }
    }
    
    mutating func updateKey(_ updatedKey: APIKeyEntry) {
        if let index = keys.firstIndex(where: { $0.id == updatedKey.id }) {
            keys[index] = updatedKey
        }
    }
    
    mutating func getNextKey() -> APIKeyEntry? {
        let activeKeys = self.activeKeys
        guard !activeKeys.isEmpty else { return nil }
        
        switch rotationStrategy {
        case .roundRobin:
            let key = activeKeys[currentKeyIndex % activeKeys.count]
            currentKeyIndex = (currentKeyIndex + 1) % activeKeys.count
            return key
            
        case .random:
            return activeKeys.randomElement()
            
        case .preferFirst:
            return activeKeys.first
        }
    }
    
    func getCurrentKey() -> APIKeyEntry? {
        let activeKeys = self.activeKeys
        guard !activeKeys.isEmpty else { return nil }
        return activeKeys[currentKeyIndex % activeKeys.count]
    }
}

struct APIKeyStore: Codable {
    var version: String = "2.0" // Bumped version for new schema
    var providers: [String: ProviderConfig] = [:]
    var lastModified: Date = Date()
    
    mutating func addKey(_ key: APIKeyEntry, for provider: AIProvider) {
        if providers[provider.rawValue] == nil {
            providers[provider.rawValue] = ProviderConfig()
        }
        providers[provider.rawValue]?.addKey(key)
        lastModified = Date()
    }
    
    mutating func removeKey(withId id: UUID, for provider: AIProvider) {
        providers[provider.rawValue]?.removeKey(withId: id)
        lastModified = Date()
    }
    
    mutating func updateKey(_ key: APIKeyEntry, for provider: AIProvider) {
        providers[provider.rawValue]?.updateKey(key)
        lastModified = Date()
    }
    
    mutating func getNextAPIKey(for provider: AIProvider) -> String? {
        return providers[provider.rawValue]?.getNextKey()?.apiKey
    }
    
    func getCurrentAPIKey(for provider: AIProvider) -> String? {
        return providers[provider.rawValue]?.getCurrentKey()?.apiKey
    }
    
    func getKeys(for provider: AIProvider) -> [APIKeyEntry] {
        return providers[provider.rawValue]?.keys ?? []
    }
    
    func hasActiveKeys(for provider: AIProvider) -> Bool {
        return providers[provider.rawValue]?.hasActiveKeys ?? false
    }
    
    var configuredProviders: [AIProvider] {
        return providers.compactMap { key, config in
            guard config.hasActiveKeys else { return nil }
            return AIProvider(rawValue: key)
        }
    }
    
    mutating func setRotationStrategy(_ strategy: ProviderConfig.RotationStrategy, for provider: AIProvider) {
        providers[provider.rawValue]?.rotationStrategy = strategy
        lastModified = Date()
    }
    
    func getRotationStrategy(for provider: AIProvider) -> ProviderConfig.RotationStrategy {
        return providers[provider.rawValue]?.rotationStrategy ?? .roundRobin
    }
}

class APIKeyManagerOptimized {
    static let shared = APIKeyManagerOptimized()
    
    // MARK: - Private Properties
    private var keyStore = APIKeyStore()
    private var hasLoadedKeys = false
    
    // In-memory cache for performance optimization
    private var readCache: [String: String] = [:]
    private var cacheExpiry: Date = Date()
    private let cacheLifetime: TimeInterval = 300 // 5 minutes
    
    // File-based storage paths
    private let configDirectory: URL
    private let configFile: URL
    
    // MARK: - Initialization
    private init() {
        // Set up config directory: ~/.config/mimo/
        let homeDirectory = FileManager.default.homeDirectoryForCurrentUser
        configDirectory = homeDirectory.appendingPathComponent(".config").appendingPathComponent("mimo")
        configFile = configDirectory.appendingPathComponent("config.json")
        
        createConfigDirectoryIfNeeded()
        loadAPIKeyStore()
    }
    
    // MARK: - File System Setup
    private func createConfigDirectoryIfNeeded() {
        do {
            try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true, attributes: nil)
            print("✅ Config directory created/verified: \(configDirectory.path)")
        } catch {
            print("❌ Error creating config directory: \(error)")
        }
    }
    
    // MARK: - Cache Management
    private func isCacheValid() -> Bool {
        return Date() < cacheExpiry
    }
    
    private func clearCache() {
        readCache.removeAll()
        cacheExpiry = Date()
    }
    
    private func updateCache() {
        readCache.removeAll()
        cacheExpiry = Date().addingTimeInterval(cacheLifetime)
        
        // Pre-populate cache with current keys for all providers
        for provider in AIProvider.allCases {
            if let currentKey = keyStore.getCurrentAPIKey(for: provider) {
                readCache[provider.rawValue] = currentKey
            }
        }
    }
    
    // MARK: - File Operations
    private func loadAPIKeyStore() {
        guard !hasLoadedKeys else { return }
        hasLoadedKeys = true
        
        // Check if config file exists
        guard FileManager.default.fileExists(atPath: configFile.path) else {
            print("ℹ️ No config file found, trying legacy migration")
            return
        }
        
        do {
            let data = try Data(contentsOf: configFile)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            keyStore = try decoder.decode(APIKeyStore.self, from: data)
            updateCache() // Populate cache after loading
            print("✅ Provider store loaded from file (v\(keyStore.version))")
            print("🔑 Active providers: \(keyStore.configuredProviders.map(\.displayName).joined(separator: ", "))")
        } catch {
            print("❌ Error loading config file: \(error)")
            keyStore = APIKeyStore()
        }
    }
    
    private func saveAPIKeyStore() {
        do {
            // Create encoder with pretty printing for readability
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            
            let data = try encoder.encode(keyStore)
            try data.write(to: configFile)
            
            updateCache() // Refresh cache after save
            print("✅ Provider store saved to file: \(configFile.path)")
        } catch {
            print("❌ Error saving config file: \(error)")
        }
    }
    
    private func deleteAPIKeyStore() {
        do {
            if FileManager.default.fileExists(atPath: configFile.path) {
                try FileManager.default.removeItem(at: configFile)
                print("✅ Config file deleted")
            }
        } catch {
            print("❌ Error deleting config file: \(error)")
        }
    }
    
    
    // MARK: - Public API - Key Management
    func addAPIKey(_ apiKey: String, name: String = "", for provider: AIProvider) {
        guard !apiKey.isEmpty else {
            print("❌ Cannot add empty API key")
            return
        }
        
        let entry = APIKeyEntry(apiKey: apiKey, name: name)
        keyStore.addKey(entry, for: provider)
        
        // Auto-set round-robin if multiple active keys
        ensureRoundRobinForMultipleKeys(provider)
        
        saveAPIKeyStore()
        
        print("✅ Added key for \(provider.displayName): \(entry.name)")
    }
    
    func removeAPIKey(withId id: UUID, for provider: AIProvider) {
        keyStore.removeKey(withId: id, for: provider)
        saveAPIKeyStore()
        print("🗑️ Removed key from \(provider.displayName)")
    }
    
    func removeKey(_ id: UUID, for provider: AIProvider) {
        removeAPIKey(withId: id, for: provider)
    }
    
    func updateAPIKey(_ key: APIKeyEntry, for provider: AIProvider) {
        keyStore.updateKey(key, for: provider)
        
        // Auto-set round-robin if multiple active keys
        ensureRoundRobinForMultipleKeys(provider)
        
        saveAPIKeyStore()
        print("📝 Updated key for \(provider.displayName): \(key.name)")
    }
    
    func updateKey(_ key: APIKeyEntry, for provider: AIProvider) {
        updateAPIKey(key, for: provider)
    }
    
    func setKeyActive(_ id: UUID, for provider: AIProvider, active: Bool) {
        let keys = getKeys(for: provider)
        if let key = keys.first(where: { $0.id == id }) {
            let updatedKey = key.withActiveStatus(active)
            updateAPIKey(updatedKey, for: provider)
        }
    }
    
    func getKeys(for provider: AIProvider) -> [APIKeyEntry] {
        if !hasLoadedKeys {
            loadAPIKeyStore()
        }
        return keyStore.getKeys(for: provider)
    }
    
    // MARK: - Public API - Key Rotation & Usage
    func getAPIKey(for provider: AIProvider) -> String? {
        if !hasLoadedKeys {
            loadAPIKeyStore()
        }
        
        // Use cache if valid
        if isCacheValid(), let cachedKey = readCache[provider.rawValue] {
            return cachedKey
        }
        
        // Get current key without rotation
        return keyStore.getCurrentAPIKey(for: provider)
    }
    
    func getNextAPIKey(for provider: AIProvider) -> String? {
        if !hasLoadedKeys {
            loadAPIKeyStore()
        }
        
        let nextKey = keyStore.getNextAPIKey(for: provider)
        
        // Update cache and save store (rotation state changed)
        if nextKey != nil {
            readCache[provider.rawValue] = nextKey
            saveAPIKeyStore() // Save rotation state
        }
        
        return nextKey
    }
    
    func getCurrentProviderAPIKey() -> String? {
        let providerString = UserDefaults.standard.string(forKey: "SelectedProvider") ?? "openai"
        guard let provider = AIProvider(rawValue: providerString) else {
            return getAPIKey(for: .openai)
        }
        return getAPIKey(for: provider)
    }
    
    func rotateToNextKey(for provider: AIProvider) -> String? {
        return getNextAPIKey(for: provider)
    }
    
    func rotateKey(for provider: AIProvider) {
        _ = getNextAPIKey(for: provider)
    }
    
    // MARK: - Public API - Provider Configuration
    func setRotationStrategy(_ strategy: ProviderConfig.RotationStrategy, for provider: AIProvider) {
        keyStore.setRotationStrategy(strategy, for: provider)
        saveAPIKeyStore()
        print("🔄 Set rotation strategy for \(provider.displayName): \(strategy.displayName)")
    }
    
    func getRotationStrategy(for provider: AIProvider) -> ProviderConfig.RotationStrategy {
        return keyStore.getRotationStrategy(for: provider)
    }
    
    // MARK: - Private Helper Methods
    private func ensureRoundRobinForMultipleKeys(_ provider: AIProvider) {
        let activeKeyCount = keyStore.getKeys(for: provider).filter { $0.isActive }.count
        if activeKeyCount > 1 {
            // Auto-set to round-robin when multiple keys are active
            keyStore.setRotationStrategy(.roundRobin, for: provider)
            print("🔄 Auto-enabled round-robin for \(provider.displayName) (\(activeKeyCount) active keys)")
        }
    }
    
    // MARK: - Public API - Provider Status
    func hasAPIKey(for provider: AIProvider) -> Bool {
        if !hasLoadedKeys {
            loadAPIKeyStore()
        }
        return keyStore.hasActiveKeys(for: provider)
    }
    
    func hasAPIKey() -> Bool {
        let providerString = UserDefaults.standard.string(forKey: "SelectedProvider") ?? "openai"
        guard let provider = AIProvider(rawValue: providerString) else {
            return hasAPIKey(for: .openai)
        }
        return hasAPIKey(for: provider)
    }
    
    func getConfiguredProviders() -> [AIProvider] {
        if !hasLoadedKeys {
            loadAPIKeyStore()
        }
        return keyStore.configuredProviders
    }
    
    // MARK: - Public API - Bulk Operations
    func deleteAllKeys(for provider: AIProvider) {
        keyStore.providers[provider.rawValue] = ProviderConfig()
        saveAPIKeyStore()
        print("🗑️ Deleted all keys for \(provider.displayName)")
    }
    
    func deleteAllKeys() {
        keyStore = APIKeyStore()
        saveAPIKeyStore()
        print("🗑️ Deleted all keys for all providers")
    }
    
    // MARK: - Development & Testing
    func clearMemoryCache() {
        hasLoadedKeys = false
        keyStore = APIKeyStore()
        clearCache()
    }
    
    func getStoreInfo() -> [String: Any] {
        if !hasLoadedKeys {
            loadAPIKeyStore()
        }
        
        var providerInfo: [String: [String: Any]] = [:]
        for provider in AIProvider.allCases {
            let keys = getKeys(for: provider)
            providerInfo[provider.rawValue] = [
                "keyCount": keys.count,
                "activeKeys": keys.filter { $0.isActive }.count,
                "rotationStrategy": getRotationStrategy(for: provider).displayName
            ]
        }
        
        return [
            "version": keyStore.version,
            "lastModified": keyStore.lastModified,
            "configuredProviders": keyStore.configuredProviders.map(\.rawValue),
            "providerDetails": providerInfo,
            "cacheValid": isCacheValid()
        ]
    }
    
    // MARK: - Legacy Compatibility
    func saveAPIKey(_ apiKey: String, for provider: AIProvider) {
        addAPIKey(apiKey, name: "", for: provider)
    }
    
    func saveAPIKey(_ apiKey: String) {
        addAPIKey(apiKey, for: .openai)
    }
    
    func getAPIKey() -> String? {
        return getCurrentProviderAPIKey()
    }
    
    func deleteAPIKey(for provider: AIProvider) {
        deleteAllKeys(for: provider)
    }
    
    func deleteAPIKey() {
        let providerString = UserDefaults.standard.string(forKey: "SelectedProvider") ?? "openai"
        guard let provider = AIProvider(rawValue: providerString) else {
            deleteAllKeys(for: .openai)
            return
        }
        deleteAllKeys(for: provider)
    }
}
