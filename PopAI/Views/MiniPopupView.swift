import SwiftUI
import AppKit
import Combine

// Mini popup (formerly Compact Translate)
class MiniPopupPanel: NSPanel {
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }
    override var acceptsFirstResponder: Bool { return true }
    var onSpacebarPressed: (() -> Void)?
    override func resignKey() {
        super.resignKey()
        self.orderOut(nil)
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            self.orderOut(nil)
            return
        }
        if event.keyCode == 49 {
            onSpacebarPressed?()
            return
        }
        if event.modifierFlags.contains(.command) && event.keyCode == 6 {
            NotificationCenter.default.post(name: Notification.Name("revertToOriginalInput"), object: nil)
            return
        }
        super.keyDown(with: event)
    }
}

class MiniPopup: NSObject {
    private var window: MiniPopupPanel?
    private let appState: AppState
    private var hostingController: NSHostingController<MiniPopupView>?
    private let windowWidth: CGFloat = 500
    private let windowHeight: CGFloat = 50
    var isVisible: Bool {
        window?.isVisible ?? false
    }
    init(appState: AppState) {
        self.appState = appState
        super.init()
        setupWindow()
    }
    private func setupWindow() {
        let contentView = MiniPopupView(appState: appState) { [weak self] in
            self?.hide()
        }
        hostingController = NSHostingController(rootView: contentView)
        window = MiniPopupPanel(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window?.onSpacebarPressed = { [weak self] in
            Task { @MainActor in
                self?.continueTranslation()
            }
        }
        window?.level = .floating
        window?.isOpaque = false
        window?.backgroundColor = .clear
        window?.hasShadow = true
        window?.contentViewController = hostingController
        window?.isMovableByWindowBackground = true
        window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }
    @MainActor
    private func continueTranslation() {
        appState.responseText = ""
        appState.inputText = ""
        appState.errorMessage = nil
        appState.isProcessing = false
        NotificationCenter.default.post(name: Notification.Name("clearOriginalInput"), object: nil)
        NotificationCenter.default.post(name: Notification.Name("focusTranslateTextField"), object: nil)
    }
    @MainActor
    func show() {
        guard let window = window else { return }
        if window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            appState.inputText = ""
            NotificationCenter.default.post(name: Notification.Name("focusTranslateTextField"), object: nil)
            return
        }
        let currentScreen = NSScreen.screens.first { screen in
            let mouseLocation = NSEvent.mouseLocation
            return screen.frame.contains(mouseLocation)
        } ?? NSScreen.main
        if let screen = currentScreen {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.origin.x + (screenFrame.width - windowWidth) / 2
            let y = screenFrame.origin.y + (screenFrame.height - windowHeight) / 2 + 100
            window.setFrame(NSRect(x: x, y: y, width: windowWidth, height: windowHeight), display: false)
        }
        appState.inputText = ""
        appState.responseText = ""
        appState.errorMessage = nil
        appState.isProcessing = false
        appState.isCompactTranslateMode = true
        if let translateSkill = Skill.defaultSkills.first(where: { $0.name == "Translate" }) {
            appState.selectedSkill = translateSkill
        }
        window.alphaValue = 0
        window.orderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeKey()
        NotificationCenter.default.post(name: Notification.Name("focusTranslateTextField"), object: nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true
            window.animator().alphaValue = 1.0
        }
    }
    func hide() {
        guard let window = window, window.isVisible else { return }
        Task { @MainActor in
            appState.isCompactTranslateMode = false
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            context.allowsImplicitAnimation = true
            window.animator().alphaValue = 0.0
        }) {
            window.orderOut(nil)
            window.alphaValue = 1.0
        }
    }
}

// Notification names are now declared only once elsewhere

struct MiniPopupView: View {
    @ObservedObject var appState: AppState
    @State private var isInputFocused: Bool = false
    @State private var focusNotificationSubscriber: AnyCancellable?
    @State private var revertNotificationSubscriber: AnyCancellable?
    @State private var clearNotificationSubscriber: AnyCancellable?
    @State private var originalInput: String = ""
    let onDismiss: () -> Void
    private var theme: ThemeColors {
        appState.themeManager.colors
    }
    var body: some View {
        VStack(spacing: 0) {
            if !appState.responseText.isEmpty && !appState.isProcessing {
                HStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(appState.responseText)
                            .font(.system(size: 14))
                            .foregroundColor(theme.primaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 20)
                    if appState.showCopiedIndicator {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(.green)
                            Text("Copied")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.green)
                        }
                        .transition(.opacity)
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "space")
                                .font(.system(size: 11))
                                .foregroundColor(theme.secondaryText)
                            Text("Space = Next")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(theme.secondaryText)
                        }
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            } else {
                HStack(spacing: 12) {
                    CompactTextField(
                        text: $appState.inputText,
                        placeholder: appState.isProcessing ? "Translating..." : "Type to translate...",
                        isDisabled: appState.isProcessing,
                        onSubmit: handleSubmit,
                        onEscape: onDismiss,
                        isFocused: $isInputFocused,
                        theme: theme
                    )
                    .frame(maxWidth: .infinity)
                    ZStack {
                        Color.clear
                            .frame(width: 20, height: 20)
                        if appState.isProcessing {
                            ProgressView()
                                .scaleEffect(0.6)
                                .progressViewStyle(CircularProgressViewStyle(tint: theme.accentPrimary))
                        }
                    }
                    .frame(width: 20, height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .frame(width: 500, height: 50)
        .glassEffect(
            backgroundColor: theme.primaryBackground,
            opacity: 0.98,
            blur: 10
        )
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(theme.border.opacity(0.6), lineWidth: 1)
        )
        .shadow(
            color: theme.shadow.opacity(0.3),
            radius: 8,
            x: 0,
            y: 4
        )
        .onAppear {
            if !isInputFocused {
                isInputFocused = true
            }
            setupFocusNotification()
            setupRevertNotification()
            setupClearNotification()
        }
        .onDisappear {
            focusNotificationSubscriber?.cancel()
            revertNotificationSubscriber?.cancel()
            clearNotificationSubscriber?.cancel()
        }
    }
    private func handleSubmit() {
        guard !appState.inputText.isEmpty else { return }
        originalInput = appState.inputText
        if let translateSkill = Skill.defaultSkills.first(where: { $0.name == "Translate" }) {
            appState.selectedSkill = translateSkill
        }
        appState.isProcessing = true
        appState.errorMessage = nil
        appState.responseText = ""
        Task {
            await OpenAIService.shared.generateResponse(
                prompt: appState.inputText,
                skill: appState.selectedSkill,
                history: [],
                appState: appState
            )
        }
    }
    private func setupFocusNotification() {
        focusNotificationSubscriber = NotificationCenter.default
            .publisher(for: Notification.Name("focusTranslateTextField"))
            .sink { _ in
                if !isInputFocused {
                    isInputFocused = true
                }
            }
    }
    private func setupRevertNotification() {
        revertNotificationSubscriber = NotificationCenter.default
            .publisher(for: Notification.Name("revertToOriginalInput"))
            .sink { _ in
                revertToOriginal()
            }
    }
    private func setupClearNotification() {
        clearNotificationSubscriber = NotificationCenter.default
            .publisher(for: Notification.Name("clearOriginalInput"))
            .sink { _ in
                originalInput = ""
            }
    }
    private func revertToOriginal() {
        if !appState.responseText.isEmpty && !originalInput.isEmpty {
            appState.responseText = ""
            appState.inputText = originalInput
            appState.isProcessing = false
            if isInputFocused {
                isInputFocused = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    if !self.isInputFocused {
                        self.isInputFocused = true
                    }
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    if !self.isInputFocused {
                        self.isInputFocused = true
                    }
                }
            }
        }
    }
}

struct CompactTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isDisabled: Bool
    var onSubmit: () -> Void
    var onEscape: (() -> Void)? = nil
    @Binding var isFocused: Bool
    let theme: ThemeColors
    
    func makeNSView(context: Context) -> CompactTranslateTextField {
        let textField = CompactTranslateTextField()
        textField.placeholderString = placeholder
        textField.delegate = context.coordinator
        textField.isBordered = false
        textField.backgroundColor = .clear
        textField.focusRingType = .none
        textField.font = .systemFont(ofSize: 14)
        textField.isEditable = !isDisabled
        textField.isSelectable = true
        
        // Configure for unlimited text input with horizontal scrolling - KEY FIXES
        if let cell = textField.cell as? NSTextFieldCell {
            cell.isScrollable = true
            cell.wraps = false
            cell.lineBreakMode = .byCharWrapping  // Better for horizontal scrolling
            cell.usesSingleLineMode = false  // CRITICAL: Allow multi-character input
            cell.truncatesLastVisibleLine = false
            cell.sendsActionOnEndEditing = false
        }
        
        // Set text field properties for unlimited input with horizontal scrolling
        textField.maximumNumberOfLines = 1
        textField.allowsEditingTextAttributes = false
        textField.importsGraphics = false
        textField.isAutomaticTextCompletionEnabled = false
        textField.allowsCharacterPickerTouchBarItem = false
        // Call the configuration method to ensure proper setup
        textField.configureForUnlimitedText()
        
        // Set initial text
        textField.stringValue = text
        
        // Set colors
        updateAppearance(textField)
        
        return textField
    }
    
    func updateNSView(_ nsView: CompactTranslateTextField, context: Context) {
        // CRITICAL: Only update the text field's stringValue if we're not currently typing
        // AND the text field is not the first responder (not actively being edited)
        // This prevents text from being overwritten while user is typing
        if !context.coordinator.isUpdating && nsView.stringValue != text &&
           nsView.window?.firstResponder != nsView && nsView.window?.firstResponder != nsView.currentEditor() {
            nsView.stringValue = text
        }
        
        nsView.isEditable = !isDisabled
        nsView.placeholderString = placeholder
        
        // Update appearance
        updateAppearance(nsView)
        
        // Handle focus state - be more careful about when to focus
        if isFocused && nsView.window?.firstResponder != nsView && nsView.window?.firstResponder != nsView.currentEditor() {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    private func updateAppearance(_ textField: NSTextField) {
        if let nsColor = NSColor(theme.primaryText) {
            textField.textColor = nsColor
        }
        
        let placeholderColor = NSColor(theme.placeholderText) ?? .placeholderTextColor
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: placeholderColor,
            .font: NSFont.systemFont(ofSize: 14)
        ]
        
        textField.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: attributes
        )
    }
    
    class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CompactTextField
        var isUpdating = false
        
        init(_ parent: CompactTextField) {
            self.parent = parent
        }
        
        func controlTextDidChange(_ obj: Notification) {
            if let textField = obj.object as? NSTextField {
                isUpdating = true
                parent.text = textField.stringValue
                isUpdating = false
                
                // Ensure the cursor remains visible by scrolling to the end
                if let editor = textField.currentEditor() as? NSTextView {
                    // Scroll to the end of the text to show what's being typed
                    let range = NSRange(location: editor.string.count, length: 0)
                    editor.scrollRangeToVisible(range)
                }
            }
        }
        
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            // Handle ESC key to dismiss the compact translate window
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onEscape?()
                return true
            }
            return false
        }
        
        func controlTextDidBeginEditing(_ obj: Notification) {
            parent.isFocused = true
        }
        
        func controlTextDidEndEditing(_ obj: Notification) {
            parent.isFocused = false
        }
    }
}

class CompactTranslateTextField: NSTextField {
    override var acceptsFirstResponder: Bool {
        return true
    }
    
    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        // Configure the field editor for horizontal scrolling when becoming first responder
        if result, let editor = self.currentEditor() as? NSTextView {
            // Critical: Configure text view for horizontal scrolling
            editor.isHorizontallyResizable = true  // Allow horizontal resizing
            editor.isVerticallyResizable = false
            editor.textContainer?.widthTracksTextView = false
            editor.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: self.frame.height)
            editor.textContainer?.lineBreakMode = .byCharWrapping  // Better for scrolling
            editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: self.frame.height)
            editor.minSize = NSSize(width: self.frame.width, height: self.frame.height)
            editor.isAutomaticQuoteSubstitutionEnabled = false
            editor.isAutomaticDashSubstitutionEnabled = false
        }
        return result
    }
    
    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
        // Ensure field accommodates longer text and scrolls properly
        if let cell = self.cell as? NSTextFieldCell {
            // Force the view to refresh its display
            self.needsDisplay = true
            
            // Always ensure scrolling is enabled for any text length
            cell.isScrollable = true
            
            // Scroll to show the cursor position when typing
            if let editor = self.currentEditor() as? NSTextView {
                editor.scrollRangeToVisible(editor.selectedRange())
            }
        }
    }
    
    // Configure the text field to accept unlimited text
    override func awakeFromNib() {
        super.awakeFromNib()
        configureForUnlimitedText()
    }
    
    func configureForUnlimitedText() {
        // Remove any text length restrictions
        if let cell = self.cell as? NSTextFieldCell {
            cell.isScrollable = true
            cell.wraps = false
            cell.lineBreakMode = .byCharWrapping  // Better for horizontal scrolling
            cell.usesSingleLineMode = false  // KEY FIX: Allow multi-character input
            cell.truncatesLastVisibleLine = false
            cell.sendsActionOnEndEditing = false
        }
        
        // Set text field properties for unlimited input with horizontal scrolling
        self.maximumNumberOfLines = 1
        self.allowsEditingTextAttributes = false
        self.importsGraphics = false
        self.isAutomaticTextCompletionEnabled = false
        self.allowsCharacterPickerTouchBarItem = false
        self.lineBreakMode = .byCharWrapping
    }
}

extension NSColor {
    convenience init?(_ color: Color) {
        // Use NSColor's built-in SwiftUI Color support
        self.init(color)
    }
}
