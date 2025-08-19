import SwiftUI

// MARK: - Main Settings View
struct SettingsView: View {
    @ObservedObject var appState: AppState
    @StateObject private var viewModel = SettingsViewModelSimplified()
    let onDismiss: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            SettingsHeader()
            
            Divider()
            
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    // Simplified API Configuration with Provider Selection
                    SimplifiedAPIProviderSection(configuration: viewModel.apiConfiguration)
                    
                    // Enhanced Model Configuration Section
                    if let selectedProvider = viewModel.apiConfiguration.selectedProvider {
                        EnhancedModelConfigurationSection(
                            provider: selectedProvider,
                            modelConfiguration: viewModel.modelConfiguration
                        )
                    }
                    
                    CustomSkillsSection(skillsModel: viewModel.customSkills)
                    
                    KeyboardShortcutsSection()
                }
                .padding()
            }
            
            Divider()
            
            SettingsFooter(onDismiss: onDismiss)
        }
        .frame(width: 600, height: 500)
        .onAppear {
            viewModel.loadConfiguration()
        }
        .onDisappear {
            viewModel.saveConfiguration()
        }
    }
}

struct SimplifiedAPIProviderSection: View {
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        SettingsSection(title: "API Configuration", icon: "key.fill") {
            VStack(alignment: .leading, spacing: 20) {
                // Provider Selection
                ProviderSelectionSection(configuration: configuration)
                
                Divider()
                
                // Keys for Selected Provider
                if let selectedProvider = configuration.selectedProvider {
                    APIKeysForProviderSection(provider: selectedProvider, configuration: configuration)
                } else {
                    EmptyProviderSelectionView()
                }
            }
        }
    }
}

struct EnhancedModelConfigurationSection: View {
    let provider: AIProvider
    @ObservedObject var modelConfiguration: ModelConfigurationModel
    
    var body: some View {
        SettingsSection(title: "\(provider.displayName) Model Settings", icon: "cpu") {
            VStack(alignment: .leading, spacing: 20) {
                // Model Selection
                ModelSelectionView(provider: provider, modelConfiguration: modelConfiguration)
                
                Divider()
                
                // Info about fixed parameters
                FixedParametersInfo()
            }
        }
    }
}

struct CustomSkillsSection: View {
    @ObservedObject var skillsModel: CustomSkillsModel
    
    var body: some View {
        SettingsSection(title: "Custom Skills", icon: "sparkles.rectangle.stack") {
            VStack(alignment: .leading, spacing: 16) {
                // Add new skill form
                CustomSkillForm(skillsModel: skillsModel)
                
                Divider()
                
                // List existing skills
                CustomSkillsList(skillsModel: skillsModel)
            }
        }
    }
}

struct KeyboardShortcutsSection: View {
    var body: some View {
        EnhancedKeyboardShortcutsSection()
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    let content: Content
    
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    
    var body: some View {
        GroupBox(label: Label(title, systemImage: icon)) {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.vertical, 8)
        }
    }
}

struct CustomSkillForm: View {
    @ObservedObject var skillsModel: CustomSkillsModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Skill Name",
                     text: $skillsModel.newSkillName,
                     prompt: Text("Enter skill name..."))
                .textFieldStyle(.roundedBorder)
            
            ZStack(alignment: .topLeading) {
                TextEditor(text: $skillsModel.newSkillPrompt)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 80)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                    )
                
                if skillsModel.newSkillPrompt.isEmpty {
                    Text("Enter system prompt...")
                        .foregroundColor(.gray)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .allowsHitTesting(false)
                }
            }
            
            HStack {
                Spacer()
                Button("Add Skill") {
                    skillsModel.addSkill()
                }
                .disabled(!skillsModel.canAddSkill)
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

struct CustomSkillsList: View {
    @ObservedObject var skillsModel: CustomSkillsModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if skillsModel.skills.isEmpty {
                Text("No custom skills added yet.")
                    .foregroundColor(.secondary)
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical)
            } else {
                Text("Custom Skills:")
                    .font(.headline)
                
                ForEach(skillsModel.skills) { skill in
                    CustomSkillRow(skill: skill) {
                        skillsModel.removeSkill(skill)
                    }
                }
            }
        }
    }
}

struct FixedParametersInfo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Model Parameters")
                .font(.headline)
                .foregroundColor(.primary)
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Temperature:")
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text("0.7 (Fixed)")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Max Tokens:")
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Text("64,000 (Fixed)")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
            .cornerRadius(8)
            
            Text("Temperature and max tokens are fixed at optimal values for consistent performance.")
                .font(.caption)
                .foregroundColor(.secondary)
                .italic()
        }
    }
}

struct CustomSkillRow: View {
    let skill: Skill
    let onDelete: () -> Void
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(skill.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                
                Text(skill.systemPrompt)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            
            Spacer()
            
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
            .help("Delete skill")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.3))
        .cornerRadius(8)
    }
}

struct EnhancedKeyboardShortcutsSection: View {
    @StateObject private var shortcutConfig = KeyboardShortcutConfiguration.shared
    @State private var isRecordingMainPopup = false
    @State private var isRecordingCompactTranslate = false
    @State private var showingConflictAlert = false
    @State private var conflictMessage = ""
    
    var body: some View {
        SettingsSection(title: "Keyboard Shortcuts", icon: "keyboard") {
            VStack(alignment: .leading, spacing: 16) {
                // Main Popup Shortcut
                ShortcutRecorderRow(
                    label: "Show Main Popup:",
                    shortcut: shortcutConfig.mainPopupShortcut,
                    isRecording: $isRecordingMainPopup,
                    onRecord: { newShortcut in
                        if !checkForConflict(newShortcut, isMainPopup: true) {
                            shortcutConfig.mainPopupShortcut = newShortcut
                            shortcutConfig.save()
                        }
                    }
                )
                
                // Compact Translate Shortcut
                ShortcutRecorderRow(
                    label: "Quick Translate:",
                    shortcut: shortcutConfig.compactTranslateShortcut,
                    isRecording: $isRecordingCompactTranslate,
                    onRecord: { newShortcut in
                        if !checkForConflict(newShortcut, isMainPopup: false) {
                            shortcutConfig.compactTranslateShortcut = newShortcut
                            shortcutConfig.save()
                        }
                    }
                )
                
                Divider()
                
                // Fixed shortcuts info
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fixed Shortcuts (when popup is open):")
                        .font(.headline)
                    
                    ShortcutInfoRow(keys: "Enter", description: "Submit prompt")
                    ShortcutInfoRow(keys: "⌘Enter", description: "Submit and paste response")
                    ShortcutInfoRow(keys: "ESC", description: "Close all popups / Clear session")
                    ShortcutInfoRow(keys: "Space", description: "Continue (in Quick Translate)")
                    ShortcutInfoRow(keys: "⌘Z", description: "Revert to original (in Quick Translate)")
                }
                .padding(.vertical, 8)
                
                // Reset button
                HStack {
                    Spacer()
                    Button("Reset to Defaults") {
                        shortcutConfig.resetToDefaults()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .alert("Shortcut Conflict", isPresented: $showingConflictAlert) {
            Button("OK") { }
        } message: {
            Text(conflictMessage)
        }
    }
    
    private func checkForConflict(_ newShortcut: KeyboardShortcut, isMainPopup: Bool) -> Bool {
        // Check if the new shortcut conflicts with the other one
        let otherShortcut = isMainPopup ? shortcutConfig.compactTranslateShortcut : shortcutConfig.mainPopupShortcut
        
        if newShortcut == otherShortcut {
            conflictMessage = "This shortcut is already used for \(isMainPopup ? "Quick Translate" : "Show Main Popup"). Please choose a different shortcut."
            showingConflictAlert = true
            return true
        }
        
        return false
    }
}

struct ShortcutRecorderRow: View {
    let label: String
    let shortcut: KeyboardShortcut
    @Binding var isRecording: Bool
    let onRecord: (KeyboardShortcut) -> Void
    
    var body: some View {
        HStack {
            Text(label)
                .frame(width: 140, alignment: .leading)
            
            ShortcutRecorderField(
                shortcut: shortcut,
                isRecording: $isRecording,
                onRecord: onRecord
            )
            .frame(width: 200)
            
            Spacer()
        }
    }
}

struct ShortcutInfoRow: View {
    let keys: String
    let description: String
    
    var body: some View {
        HStack {
            Text(keys)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.blue)
                .frame(width: 80, alignment: .leading)
            
            Text(description)
                .foregroundColor(.primary)
            
            Spacer()
        }
        .padding(.vertical, 2)
    }
}

struct ShortcutRecorderField: NSViewRepresentable {
    let shortcut: KeyboardShortcut
    @Binding var isRecording: Bool
    let onRecord: (KeyboardShortcut) -> Void
    
    func makeNSView(context: Context) -> ShortcutRecorderNSView {
        let view = ShortcutRecorderNSView()
        view.shortcut = shortcut
        view.onRecord = onRecord
        view.onRecordingChange = { recording in
            isRecording = recording
        }
        return view
    }
    
    func updateNSView(_ nsView: ShortcutRecorderNSView, context: Context) {
        nsView.shortcut = shortcut
        nsView.isRecording = isRecording
    }
}

class ShortcutRecorderNSView: NSView {
    private var button: NSButton!
    private var eventMonitor: Any?
    
    var shortcut: KeyboardShortcut? {
        didSet {
            updateButtonTitle()
        }
    }
    
    var isRecording = false {
        didSet {
            updateButtonState()
        }
    }
    
    var onRecord: ((KeyboardShortcut) -> Void)?
    var onRecordingChange: ((Bool) -> Void)?
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupButton()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupButton()
    }
    
    private func setupButton() {
        button = NSButton(frame: bounds)
        button.bezelStyle = .rounded
        button.target = self
        button.action = #selector(buttonClicked)
        button.autoresizingMask = [.width, .height]
        
        addSubview(button)
        updateButtonTitle()
    }
    
    private func updateButtonTitle() {
        if isRecording {
            button.title = "Recording... (ESC to cancel)"
            button.contentTintColor = .systemRed
        } else if let shortcut = shortcut {
            button.title = shortcut.displayName
            button.contentTintColor = nil
        } else {
            button.title = "Click to set"
            button.contentTintColor = nil
        }
    }
    
    private func updateButtonState() {
        if isRecording {
            startRecording()
        } else {
            stopRecording()
        }
        updateButtonTitle()
    }
    
    @objc private func buttonClicked() {
        onRecordingChange?(!isRecording)
    }
    
    private func startRecording() {
        // Remove any existing monitor
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        
        // Start monitoring key events
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            
            // Check for ESC to cancel
            if event.keyCode == 53 { // ESC
                self.onRecordingChange?(false)
                return nil
            }
            
            // Check for valid modifier keys
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            
            // Require at least one modifier for the shortcut
            if !modifiers.isEmpty {
                let displayName = KeyboardShortcut.createDisplayName(
                    keyCode: event.keyCode,
                    modifiers: modifiers
                )
                
                let newShortcut = KeyboardShortcut(
                    keyCode: event.keyCode,
                    modifiers: modifiers,
                    displayName: displayName
                )
                
                self.onRecord?(newShortcut)
                self.onRecordingChange?(false)
                return nil
            }
            
            return event
        }
    }
    
    private func stopRecording() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
    
    deinit {
        stopRecording()
    }
}

struct ProviderSelectionSection: View {
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Select AI Provider")
                .font(.headline)
            
            HStack {
                Text("Provider:")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                Picker("Provider", selection: $configuration.selectedProvider) {
                    Text("Select Provider...").tag(nil as AIProvider?)
                    ForEach(AIProvider.allCases, id: \.rawValue) { provider in
                        HStack {
                            Image(systemName: provider.systemIcon)
                            Text(provider.displayName)
                        }.tag(provider as AIProvider?)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 180)
                
                Spacer()
                
                // Provider Status Indicator
                if let provider = configuration.selectedProvider {
                    ProviderStatusBadge(provider: provider, configuration: configuration)
                }
            }
        }
    }
}

struct ProviderStatusBadge: View {
    let provider: AIProvider
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        HStack(spacing: 6) {
            let activeCount = configuration.getActiveKeyCount(for: provider)
            let totalCount = configuration.getTotalKeyCount(for: provider)
            
            if activeCount > 0 {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Text("\(activeCount) of \(totalCount) active")
                    .font(.caption)
                    .foregroundColor(.green)
            } else if totalCount > 0 {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                Text("\(totalCount) keys (none active)")
                    .font(.caption)
                    .foregroundColor(.orange)
            } else {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.red)
                Text("No keys")
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
}

struct ModelSelectionView: View {
    let provider: AIProvider
    @ObservedObject var modelConfiguration: ModelConfigurationModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Selected Model")
                .font(.headline)
                .foregroundColor(.primary)
            let selectedModel = modelConfiguration.getSelectedModel(for: provider)
            Picker("Model", selection: Binding(
                get: { selectedModel },
                set: { modelConfiguration.setSelectedModel($0, for: provider) }
            )) {
                ForEach(provider.models, id: \.self) { model in
                    Text(model).tag(model)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 250)
        }
    }
}

struct SettingsFooter: View {
    let onDismiss: () -> Void
    
    var body: some View {
        HStack {
            Spacer()
            Button("Close") {
                onDismiss()
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding()
    }
}

struct APIKeysForProviderSection: View {
    let provider: AIProvider
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section Header
            HStack {
                Text("\(provider.displayName) API Keys")
                    .font(.headline)
                
                Spacer()
                
                Button("Add Key") {
                    configuration.startAddingKey()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            
            // Add Key Form (if active)
            if configuration.isAddingKey {
                AddKeyFormSimplified(provider: provider, configuration: configuration)
            }
            
            // Keys List
            let keys = configuration.getKeys(for: provider)
            if keys.isEmpty && !configuration.isAddingKey {
                EmptyKeysViewSimplified(provider: provider, configuration: configuration)
            } else {
                ForEach(keys) { keyEntry in
                    APIKeyRowSimplified(keyEntry: keyEntry, provider: provider, configuration: configuration)
                }
            }
            
            // Auto-Rotation Info
            if configuration.getActiveKeyCount(for: provider) > 1 {
                AutoRotationInfoView(provider: provider, configuration: configuration)
            }
        }
    }
}

struct AutoRotationInfoView: View {
    let provider: AIProvider
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        HStack {
            Image(systemName: "arrow.triangle.2.circlepath")
                .foregroundColor(.blue)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Auto-Rotation Enabled")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.blue)
                
                Text("Keys will rotate automatically using round-robin")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Button("Rotate Now") {
                configuration.rotateKey(for: provider)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.blue.opacity(0.1))
        )
    }
}

struct APIKeyRowSimplified: View {
    let keyEntry: APIKeyEntry
    let provider: AIProvider
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    @State private var isEditing = false
    @State private var editedName = ""
    @State private var showingDeleteAlert = false
    
    var body: some View {
        HStack {
            // Toggle Switch
            Toggle("", isOn: Binding(
                get: { keyEntry.isActive },
                set: { _ in
                    configuration.toggleKeyActive(keyEntry, for: provider)
                }
            ))
            .toggleStyle(.switch)
            
            // Key Info
            VStack(alignment: .leading, spacing: 4) {
                if isEditing {
                    TextField("Key name", text: $editedName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                } else {
                    Text(keyEntry.name)
                        .font(.system(.body, weight: .medium))
                        .foregroundColor(keyEntry.isActive ? .primary : .secondary)
                }
                
                HStack(spacing: 12) {
                    Text("•••\(keyEntry.apiKey.suffix(8))")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    
                    Text("Added \(keyEntry.createdAt.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Actions
            HStack(spacing: 8) {
                if isEditing {
                    Button("Save") {
                        let updatedKey = APIKeyEntry(
                            id: keyEntry.id,
                            apiKey: keyEntry.apiKey,
                            name: editedName.isEmpty ? keyEntry.name : editedName,
                            createdAt: keyEntry.createdAt,
                            isActive: keyEntry.isActive
                        )
                        configuration.updateAPIKey(updatedKey, for: provider)
                        isEditing = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                    
                    Button("Cancel") {
                        editedName = keyEntry.name
                        isEditing = false
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.mini)
                } else {
                    Button("Edit") {
                        editedName = keyEntry.name
                        isEditing = true
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.mini)
                    
                    Button("Delete") {
                        showingDeleteAlert = true
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(.red)
                    .controlSize(.mini)
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(keyEntry.isActive ? Color.green.opacity(0.1) : Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(keyEntry.isActive ? Color.green.opacity(0.3) : Color.clear, lineWidth: 1)
        )
        .alert("Delete API Key", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                configuration.removeAPIKey(keyEntry, for: provider)
            }
        } message: {
            Text("Are you sure you want to delete '\(keyEntry.name)'?")
        }
    }
}

struct EmptyKeysViewSimplified: View {
    let provider: AIProvider
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "key.slash")
                .font(.system(size: 32))
                .foregroundColor(.secondary)
            
            Text("No API keys for \(provider.displayName)")
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            Button("Add First Key") {
                configuration.startAddingKey()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, minHeight: 100)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.3))
        )
    }
}

struct AddKeyFormSimplified: View {
    let provider: AIProvider
    @ObservedObject var configuration: SimplifiedAPIConfigurationModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Add New API Key")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Spacer()
                
                Button("Cancel") {
                    configuration.cancelAddingKey()
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Key Name:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 80, alignment: .leading)
                    
                    TextField("Optional name", text: $configuration.newKeyName)
                        .textFieldStyle(.roundedBorder)
                }
                
                HStack {
                    Text("API Key:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 80, alignment: .leading)
                    
                    SecureField(provider.apiKeyPlaceholder, text: $configuration.newKeyText)
                        .textFieldStyle(.roundedBorder)
                }
            }
            
            HStack {
                Spacer()
                
                Button("Add Key") {
                    configuration.addAPIKey(for: provider)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(configuration.newKeyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                
                if configuration.showSavedIndicator {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Added!")
                    }
                    .foregroundColor(.green)
                    .font(.caption)
                    .transition(.opacity.combined(with: .scale))
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.blue.opacity(0.3), lineWidth: 1)
        )
    }
}

struct EmptyProviderSelectionView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.up.circle")
                .font(.system(size: 32))
                .foregroundColor(.secondary)
            
            Text("Select a provider above to manage API keys")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 100)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.3))
        )
    }
}
