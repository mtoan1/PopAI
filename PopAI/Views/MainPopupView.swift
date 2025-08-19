import SwiftUI
import Combine
import AppKit

// Main popup
struct MainPopupView: View {
    @ObservedObject var appState: AppState
    @State private var showSkillDropdown = false
    @State private var isInputFocused: Bool = false
    @State private var lastPrompt: String = ""
    @State private var lastSkill: Skill?
    @State private var lastWithPaste: Bool = false
    @State private var focusNotificationSubscriber: AnyCancellable?
    @State private var showReadyToHelp: Bool = false
    @State private var readyToHelpTimer: Timer?
    @State private var isAnimating: Bool = false
    let onDismiss: () -> Void
    private var theme: ThemeColors {
        appState.themeManager.colors
    }
    private var effectiveColorScheme: ColorScheme {
        appState.themeManager.effectiveColorScheme
    }
    private var hasAnyContent: Bool {
        appState.isProcessing || !appState.responseText.isEmpty || appState.errorMessage != nil || showReadyToHelp || !hasConfiguredAPIKeys
    }
    private var hasConfiguredAPIKeys: Bool {
        APIKeyManagerOptimized.shared.getConfiguredProviders().count > 0
    }
    var body: some View {
        VStack(spacing: 0) {
            if hasAnyContent {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 10) {
                        if !hasConfiguredAPIKeys {
                            NoAPIKeyWarningView(theme: theme)
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .move(edge: .top)).combined(with: .scale(scale: 0.95)),
                                    removal: .opacity.combined(with: .move(edge: .top))
                                ))
                        }
                        else if let error = appState.errorMessage {
                            ThemedErrorView(
                                error: error,
                                theme: theme,
                                onRetry: { retryLastRequest() },
                                onClear: {
                                    appState.errorMessage = nil
                                    appState.inputText = lastPrompt
                                }
                            )
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .move(edge: .top)).combined(with: .scale(scale: 0.95)),
                                removal: .opacity.combined(with: .move(edge: .top))
                            ))
                        } else if !appState.responseText.isEmpty || appState.isProcessing {
                            ZStack(alignment: .topTrailing) {
                                CleanResultView(content: appState.responseText, theme: theme)
                                if appState.isProcessing {
                                    StreamingIndicator(theme: theme)
                                        .padding(8)
                                        .transition(.asymmetric(
                                            insertion: .opacity.combined(with: .scale(scale: 0.8)),
                                            removal: .opacity
                                        ))
                                } else {
                                    CopyButtonOverlay(
                                        theme: theme,
                                        onCopy: { copyToClipboard(appState.responseText) }
                                    )
                                    .padding(8)
                                    .transition(.asymmetric(
                                        insertion: .opacity.combined(with: .scale(scale: 0.8)),
                                        removal: .opacity
                                    ))
                                }
                            }
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .move(edge: .top)).combined(with: .scale(scale: 0.95)),
                                removal: .opacity.combined(with: .move(edge: .top))
                            ))
                        } else if showReadyToHelp {
                            UltraCompactTypingPlaceholder(theme: theme)
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.98, anchor: .center)),
                                    removal: .opacity.combined(with: .scale(scale: 0.98, anchor: .center))
                                ))
                        }
                    }
                    .padding(.top, showReadyToHelp ? 6 : 10)
                    .padding(.horizontal, 12)
                    .padding(.bottom, showReadyToHelp ? 2 : 6)
                }
                .frame(maxHeight: 720)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .top)),
                    removal: .opacity.combined(with: .move(edge: .top))
                ))
                Rectangle()
                    .fill(theme.divider.opacity(showReadyToHelp ? 0.4 : 1.0))
                    .frame(height: showReadyToHelp ? 0.5 : 1)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: showReadyToHelp)
            }
            EnhancedFinalInputView(
                appState: appState,
                onSubmit: handleSubmit
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(
                backgroundColor: theme.surfaceBackground,
                opacity: DesignConstants.Opacity.surfaceBackground,
                blur: DesignConstants.Blur.subtleBlur
            )
        }
        .frame(width: 900)
        .frame(minHeight: hasAnyContent ? nil : nil, maxHeight: 960)
        .fixedSize(horizontal: true, vertical: false)
        .glassEffect(
            backgroundColor: theme.primaryBackground,
            opacity: DesignConstants.Opacity.primaryBackground,
            blur: DesignConstants.Blur.strongBlur
        )
        .cornerRadius(DesignConstants.CornerRadius.large)
        .overlay(
            RoundedRectangle(cornerRadius: DesignConstants.CornerRadius.large)
                .stroke(theme.border.opacity(DesignConstants.Opacity.primaryBorder), lineWidth: 1)
        )
        .shadow(
            color: theme.shadow.opacity(DesignConstants.Shadow.defaultOpacity),
            radius: DesignConstants.Shadow.defaultRadius,
            x: DesignConstants.Shadow.defaultX,
            y: DesignConstants.Shadow.defaultY
        )
        .animation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0.1), value: hasAnyContent)
        .contentShape(Rectangle())
        .onTapGesture {
            NotificationCenter.default.post(name: .closeAllDropdowns, object: nil)
        }
        .onAppear {
            appState.isCompactTranslateMode = false
            isInputFocused = true
            setupKeyboardShortcuts()
            setupFocusNotification()
        }
        .onDisappear {
            focusNotificationSubscriber?.cancel()
            readyToHelpTimer?.invalidate()
        }
        .onChange(of: appState.inputText) { _, newValue in
            handleInputTextChange(newValue)
        }
        .id("\(appState.themeManager.currentTheme.rawValue)-\(appState.themeManager.effectiveColorScheme)")
    }
    private func handleSubmit(withPaste: Bool) {
        guard !appState.inputText.isEmpty else { return }
        readyToHelpTimer?.invalidate()
        readyToHelpTimer = nil
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0.1)) {
            showReadyToHelp = false
        }
        lastPrompt = appState.inputText
        lastSkill = appState.selectedSkill
        lastWithPaste = withPaste
        appState.shouldPasteResponse = withPaste
        appState.isProcessing = true
        appState.errorMessage = nil
        Task {
            await OpenAIService.shared.generateResponse(
                prompt: appState.inputText,
                skill: appState.selectedSkill,
                history: appState.conversationHistory,
                appState: appState
            )
        }
    }
    private func cancelRequest() {
        OpenAIService.shared.cancelCurrentRequest()
        appState.isProcessing = false
        appState.errorMessage = "Request cancelled"
        appState.inputText = lastPrompt
    }
    private func retryLastRequest() {
        guard !lastPrompt.isEmpty else { return }
        appState.inputText = lastPrompt
        if let skill = lastSkill {
            appState.selectedSkill = skill
        }
        appState.errorMessage = nil
        handleSubmit(withPaste: lastWithPaste)
    }
    private func setupKeyboardShortcuts() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                if appState.isProcessing {
                    cancelRequest()
                } else {
                    appState.clearSession()
                    onDismiss()
                }
                return nil
            }
            if event.modifierFlags.contains(.command) && event.keyCode == 36 {
                if !appState.inputText.isEmpty {
                    handleSubmit(withPaste: true)
                    return nil
                }
            }
            return event
        }
    }
    private func setupFocusNotification() {
        focusNotificationSubscriber = NotificationCenter.default
            .publisher(for: .focusTextField)
            .sink { _ in
                isInputFocused = false
                DispatchQueue.main.async {
                    isInputFocused = true
                }
            }
    }
    private func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        withAnimation {
            appState.showCopiedIndicator = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation {
                appState.showCopiedIndicator = false
            }
        }
    }
    private func handleInputTextChange(_ newValue: String) {
        readyToHelpTimer?.invalidate()
        readyToHelpTimer = nil
        guard !isAnimating else { return }
        if newValue.isEmpty {
            hideReadyToHelp()
        } else if !appState.isProcessing && appState.responseText.isEmpty && appState.errorMessage == nil {
            readyToHelpTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                self.showReadyToHelpPlaceholder()
            }
        } else {
            hideReadyToHelp()
        }
    }
    private func showReadyToHelpPlaceholder() {
        guard !isAnimating && !showReadyToHelp else { return }
        isAnimating = true
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0.1)) {
            showReadyToHelp = true
        } completion: {
            self.isAnimating = false
        }
    }
    private func hideReadyToHelp() {
        guard !isAnimating && showReadyToHelp else { return }
        isAnimating = true
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0.1)) {
            showReadyToHelp = false
        } completion: {
            self.isAnimating = false
        }
    }
}

struct NoAPIKeyWarningView: View {
    let theme: ThemeColors
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Warning icon and message
            HStack(spacing: 8) {
                Image(systemName: "key.slash.fill")
                    .font(.system(size: 16))
                    .foregroundColor(theme.accentPrimary)
                
                Text("API Keys Required")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(theme.primaryText)
            }
            
            Text("To use Mimo AI, you need to configure API keys for at least one AI provider. Click the menu bar icon and select Settings to add your keys.")
                .font(.system(size: 13))
                .foregroundColor(theme.secondaryText)
                .lineLimit(nil)
                .multilineTextAlignment(.leading)
            
            // Supported providers info
            VStack(alignment: .leading, spacing: 8) {
                Text("Supported Providers:")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(theme.tertiaryText)
                
                HStack(spacing: 16) {
                    ForEach(AIProvider.allCases, id: \.rawValue) { provider in
                        HStack(spacing: 4) {
                            Image(systemName: provider.systemIcon)
                                .font(.system(size: 10))
                                .foregroundColor(theme.skillAccent)
                            Text(provider.displayName)
                                .font(.system(size: 11))
                                .foregroundColor(theme.tertiaryText)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(theme.accentPrimary.opacity(0.1))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(theme.accentPrimary.opacity(0.3), lineWidth: 1)
        )
        .cornerRadius(10)
    }
}

struct ThemedErrorView: View {
    let error: String
    let theme: ThemeColors
    let onRetry: () -> Void
    let onClear: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Error icon and message
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(theme.error)
                
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(theme.error)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            // Action buttons
            HStack(spacing: 8) {
                Button(action: onRetry) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10))
                        Text("Retry")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(theme.accentPrimary)
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
                
                Button(action: onClear) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10))
                        Text("Clear")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(theme.primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(theme.tertiaryBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(theme.border, lineWidth: 1)
                    )
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
                
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(theme.error.opacity(0.1))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.error.opacity(0.3), lineWidth: 1)
        )
        .cornerRadius(8)
    }
}

struct UltraCompactTypingPlaceholder: View {
    let theme: ThemeColors
    
    @State private var shimmerOffset: CGFloat = -60
    @State private var pulseOpacity: Double = 0.4
    
    var body: some View {
        HStack(spacing: 6) {
            // Subtle animated icon
            Image(systemName: "sparkles")
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(theme.accentPrimary)
                .opacity(pulseOpacity)
                .scaleEffect(pulseOpacity > 0.5 ? 1.0 : 0.9)
            
            // Text with shimmer
            ZStack {
                Text("Ready to help...")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(theme.tertiaryText)
                
                // Shimmer overlay
                Text("Ready to help...")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.clear)
                    .overlay(
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [Color.clear, theme.accentPrimary.opacity(0.3), Color.clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 20)
                            .offset(x: shimmerOffset)
                    )
                    .clipped()
            }
            
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(height: 24) // Ultra compact
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(theme.secondaryBackground.opacity(0.5))
        )
        .onAppear {
            startAnimations()
        }
    }
    
    private func startAnimations() {
        withAnimation(
            .easeInOut(duration: 1.5)
            .repeatForever(autoreverses: true)
        ) {
            pulseOpacity = 0.7
        }
        
        withAnimation(
            .linear(duration: 1.8)
            .repeatForever(autoreverses: false)
        ) {
            shimmerOffset = 100
        }
    }
}

struct CleanResultView: View {
    let content: String
    let theme: ThemeColors
    
    var body: some View {
        Group {
            // Use optimized view for long content to prevent freezing
            if content.count > 2000 {
                // For very long content, use simple text view to prevent UI freezing
                SimpleTextView(content: content, theme: theme)
            } else {
                // For shorter content, use optimized streaming view
                OptimizedStreamingMarkdownView(content: content, theme: theme)
            }
        }
        .frame(maxHeight: 450) // Optimized height for smooth resizing
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(
            backgroundColor: theme.secondaryBackground,
            opacity: DesignConstants.Opacity.secondaryBackground,
            blur: DesignConstants.Blur.subtleBlur
        )
        .cornerRadius(DesignConstants.CornerRadius.medium)
    }
}

struct StreamingIndicator: View {
    let theme: ThemeColors
    
    @State private var isAnimating = false
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(theme.accentPrimary)
                    .frame(width: 6, height: 6)
                    .scaleEffect(isAnimating ? 1.0 : 0.5)
                    .opacity(isAnimating ? 1.0 : 0.3)
                    .animation(
                        .easeInOut(duration: 0.6)
                        .repeatForever()
                        .delay(Double(index) * 0.2),
                        value: isAnimating
                    )
            }
        }
        .padding(6)
        .background(theme.tertiaryBackground.opacity(0.9))
        .clipShape(Circle())
        .onAppear {
            isAnimating = true
        }
        .onDisappear {
            isAnimating = false
        }
    }
}

struct CopyButtonOverlay: View {
    let theme: ThemeColors
    let onCopy: () -> Void
    
    @State private var showCheckmark = false
    
    var body: some View {
        Button(action: {
            onCopy()
            animateCopyFeedback()
        }) {
            Group {
                if showCheckmark {
                    Image(systemName: "checkmark")
                        .foregroundColor(.green)
                        .font(.system(size: 12, weight: .bold))
                } else {
                    Image(systemName: "doc.on.doc")
                        .foregroundColor(theme.tertiaryText)
                        .font(.system(size: 12, weight: .medium))
                }
            }
            .padding(6)
            .background(theme.tertiaryBackground.opacity(0.9))
            .clipShape(Circle())
            .animation(.easeInOut(duration: 0.2), value: showCheckmark)
        }
        .buttonStyle(.plain)
        .help(showCheckmark ? "Copied!" : "Copy response")
        .scaleEffect(showCheckmark ? 1.1 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: showCheckmark)
    }
    
    private func animateCopyFeedback() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showCheckmark = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeInOut(duration: 0.2)) {
                showCheckmark = false
            }
        }
    }
}

struct EnhancedFinalInputView: View {
    @ObservedObject var appState: AppState
    let onSubmit: (Bool) -> Void
    
    @State private var isInputFocused: Bool = false
    
    private var theme: ThemeColors {
        appState.themeManager.colors
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Simple Skill Selector (replacing complex dropdown temporarily)
            SimpleSkillSelector(appState: appState, theme: theme)
            
            // Input Field
            inputField
                .frame(minWidth: 440)
            
            // Submit Button
            submitButton
                .frame(width: 85)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isInputFocused = true
            }
        }
    }
    
    @ViewBuilder
    private var inputField: some View {
        HStack(spacing: 8) {
            // Prompt icon
            Image(systemName: "quote.bubble")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(theme.promptAccent)
            
            // Text input
            FocusableTextField(
                text: $appState.inputText,
                placeholder: "Enter your prompt...",
                isDisabled: appState.isProcessing,
                onSubmit: { onSubmit(false) },
                isFocused: $isInputFocused
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(theme.surfaceBackground.opacity(0.8))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(
                            isInputFocused
                                ? theme.accentPrimary.opacity(0.6)
                                : theme.border.opacity(0.3),
                            lineWidth: isInputFocused ? 1.0 : 0.7
                        )
                )
        )
    }
    
    @ViewBuilder
    private var submitButton: some View {
        Button(action: {
            if appState.isProcessing {
                OpenAIService.shared.cancelCurrentRequest()
                appState.isProcessing = false
            } else {
                onSubmit(false)
            }
        }) {
            HStack(spacing: 4) {
                if appState.isProcessing {
                    Text("Cancel")
                        .font(.system(size: 11, weight: .semibold))
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10))
                } else {
                    Text("Send")
                        .font(.system(size: 11, weight: .semibold))
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 10))
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(
                        appState.isProcessing
                            ? theme.error
                            : (appState.inputText.isEmpty ? theme.tertiaryText.opacity(0.4) : theme.accentPrimary)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(appState.inputText.isEmpty && !appState.isProcessing)
        .help(appState.isProcessing ? "Cancel request" : "Send prompt")
    }
}

struct SimpleTextView: View {
    let content: String
    let theme: ThemeColors
    
    @State private var lastContentLength = 0
    @State private var autoScrollEnabled = true
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading) {
                    Text(content)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(theme.primaryText)
                        .textSelection(.enabled)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    // Anchor for auto-scroll
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
            }
            .onChange(of: content) { _, newContent in
                let currentLength = newContent.count
                if currentLength > lastContentLength && autoScrollEnabled {
                    // Content grew, scroll smoothly to bottom
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8, blendDuration: 0)) {
                            proxy.scrollTo("bottom", anchor: .bottom)
                        }
                    }
                }
                lastContentLength = currentLength
            }
            // Detect user scrolling to temporarily disable auto-scroll
            .simultaneousGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .local)
                    .onChanged { _ in
                        if autoScrollEnabled {
                            autoScrollEnabled = false
                            // Re-enable after 2 seconds of no user interaction
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                autoScrollEnabled = true
                            }
                        }
                    }
            )
        }
    }
}

struct OptimizedStreamingMarkdownView: View {
    let content: String
    let theme: ThemeColors
    
    @State private var debouncedContent: String = ""
    @State private var isStreaming: Bool = false
    @State private var updateTimer: Timer?
    @State private var lastScrollTime: TimeInterval = 0
    @State private var cachedBlocks: [OptimizedMarkdownBlock] = []
    @State private var contentHash: Int = 0
    @State private var userScrolledManually = false
    @State private var contentLength = 0
    @State private var lastContentLength = 0
    @State private var autoScrollEnabled = true
    
    // Enhanced streaming scroll parameters for smooth experience
    private let updateInterval: TimeInterval = 0.08 // Faster updates for more responsive streaming
    private let scrollDelay: TimeInterval = 0.05 // Minimal delay for immediate response
    private let minimumScrollInterval: TimeInterval = 0.1 // Quick scroll updates
    private let smoothScrollDuration: TimeInterval = 0.4 // Longer duration for smoother scroll animation
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    // Use LazyVStack for better performance with long content
                    ForEach(parseContentOptimized(debouncedContent), id: \.id) { block in
                        OptimizedMarkdownBlockView(block: block, theme: theme)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    
                    // Streaming indicator when content is being updated
                    if isStreaming {
                        HStack {
                            Text("•")
                                .foregroundColor(theme.accentPrimary)
                                .animation(.easeInOut(duration: 0.5).repeatForever(), value: isStreaming)
                            
                            Spacer()
                        }
                        .padding(.top, 4)
                    }
                    
                    // Anchor for auto-scroll
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .coordinateSpace(name: "scrollView")
            .onAppear {
                updateContent()
            }
            .onChange(of: content) { _, _ in
                handleContentChange()
            }
            .onChange(of: debouncedContent) { _, newContent in
                handleContentUpdate(newContent, proxy: proxy)
            }
            // Add gesture recognizer to detect user scrolling
            .simultaneousGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .local)
                    .onChanged { _ in
                        if autoScrollEnabled {
                            // User manually scrolled, temporarily disable auto-scroll
                            autoScrollEnabled = false
                        }
                    }
            )
        }
    }
    
    private func handleContentChange() {
        // Debounce updates to prevent excessive re-renders
        updateTimer?.invalidate()
        isStreaming = true
        
        updateTimer = Timer.scheduledTimer(withTimeInterval: updateInterval, repeats: false) { _ in
            updateContent()
        }
    }
    
    private func updateContent() {
        withAnimation(.none) { // Disable animations during streaming for performance
            debouncedContent = content
            isStreaming = false
        }
    }
    
    // Enhanced content update handler with intelligent auto-scroll
    private func handleContentUpdate(_ newContent: String, proxy: Any) {
        guard !newContent.isEmpty else { return }
        
        let currentContentLength = newContent.count
        let contentGrew = currentContentLength > lastContentLength
        lastContentLength = currentContentLength
        
        // Only auto-scroll if content grew and auto-scroll is enabled
        if contentGrew && autoScrollEnabled {
            smoothScrollToBottom(proxy: proxy)
        }
        
        // Re-enable auto-scroll after a period of no user interaction
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if !autoScrollEnabled {
                autoScrollEnabled = true
            }
        }
    }
    
    // Smooth scroll to bottom with enhanced animation
    private func smoothScrollToBottom(proxy: Any) {
        let currentTime = Date().timeIntervalSince1970
        
        // Throttle scroll updates for smooth performance
        guard currentTime - lastScrollTime >= minimumScrollInterval else { return }
        
        lastScrollTime = currentTime
        
        // Delayed smooth scroll with spring animation
        DispatchQueue.main.asyncAfter(deadline: .now() + scrollDelay) {
            withAnimation(.spring(response: smoothScrollDuration, dampingFraction: 0.8, blendDuration: 0)) {
                if let scrollProxy = proxy as? ScrollViewProxy {
                    scrollProxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }
    
    // Optimized parsing that reuses blocks when possible
    private func parseContentOptimized(_ text: String) -> [OptimizedMarkdownBlock] {
        guard !text.isEmpty else { return [] }
        
        // Simple, fast parsing for better performance
        var blocks: [OptimizedMarkdownBlock] = []
        let lines = text.components(separatedBy: .newlines)
        
        var i = 0
        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            
            if line.isEmpty {
                i += 1
                continue
            }
            
            // Fast pattern matching
            if line.hasPrefix("```") {
                // Code block
                let language = String(line.dropFirst(3).trimmingCharacters(in: .whitespaces))
                i += 1
                
                var codeLines: [String] = []
                while i < lines.count && !lines[i].hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                
                if i < lines.count { i += 1 } // Skip closing ```
                
                blocks.append(OptimizedMarkdownBlock(
                    type: .codeBlock(language: language),
                    content: codeLines.joined(separator: "\n")
                ))
            } else if line.hasPrefix("# ") {
                blocks.append(OptimizedMarkdownBlock(type: .heading(level: 1), content: String(line.dropFirst(2))))
                i += 1
            } else if line.hasPrefix("## ") {
                blocks.append(OptimizedMarkdownBlock(type: .heading(level: 2), content: String(line.dropFirst(3))))
                i += 1
            } else if line.hasPrefix("### ") {
                blocks.append(OptimizedMarkdownBlock(type: .heading(level: 3), content: String(line.dropFirst(4))))
                i += 1
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                blocks.append(OptimizedMarkdownBlock(type: .listItem, content: String(line.dropFirst(2))))
                i += 1
            } else if line.hasPrefix("> ") {
                blocks.append(OptimizedMarkdownBlock(type: .blockquote, content: String(line.dropFirst(2))))
                i += 1
            } else {
                // Paragraph - collect multiple lines for better performance
                var paragraphLines: [String] = [line]
                i += 1
                
                while i < lines.count {
                    let nextLine = lines[i].trimmingCharacters(in: .whitespaces)
                    if nextLine.isEmpty ||
                       nextLine.hasPrefix("#") ||
                       nextLine.hasPrefix("-") ||
                       nextLine.hasPrefix("*") ||
                       nextLine.hasPrefix(">") ||
                       nextLine.hasPrefix("```") {
                        break
                    }
                    paragraphLines.append(nextLine)
                    i += 1
                }
                
                blocks.append(OptimizedMarkdownBlock(
                    type: .paragraph,
                    content: paragraphLines.joined(separator: " ")
                ))
            }
        }
        
        return blocks
    }
}

struct FocusableTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isDisabled: Bool
    var onSubmit: () -> Void
    @Binding var isFocused: Bool
    
    // Get current color scheme
    @Environment(\.colorScheme) var colorScheme
    
    func makeNSView(context: Context) -> ImmediateFocusTextField {
        let textField = ImmediateFocusTextField()
        textField.placeholderString = placeholder
        textField.delegate = context.coordinator
        textField.isBordered = false
        textField.backgroundColor = .clear
        textField.focusRingType = .none
        textField.font = .systemFont(ofSize: 14)
        textField.isEditable = !isDisabled
        textField.isSelectable = true
        
        // Configure soft cursor blinking
        configureSoftCursor(textField)
        
        // Set appropriate text color based on system appearance
        updateAppearance(textField)
        
        // Configure for unlimited text entry
        if let cell = textField.cell as? NSTextFieldCell {
            cell.sendsActionOnEndEditing = false
            cell.isScrollable = true
            cell.wraps = false
            cell.lineBreakMode = .byClipping
            cell.usesSingleLineMode = false
            // Remove any text length limits
            cell.truncatesLastVisibleLine = false
        }
        
        // Set text field properties for unlimited input
        textField.maximumNumberOfLines = 1
        textField.allowsEditingTextAttributes = false
        textField.importsGraphics = false
        
        // Call the configuration method
        textField.configureForUnlimitedText()
        
        // Set initial text if available
        textField.stringValue = text
        
        return textField
    }
    
    func updateNSView(_ nsView: ImmediateFocusTextField, context: Context) {
        // IMPORTANT: Don't update the text field's stringValue while the user is typing
        // This prevents the text from being overwritten
        // Only update if the text field is not the first responder (not actively being edited)
        // OR if the coordinator isn't updating (external update)
        if !context.coordinator.isUpdating && nsView.stringValue != text {
            nsView.stringValue = text
        }
        
        nsView.isEditable = !isDisabled
        
        // Update appearance for theme changes
        updateAppearance(nsView)
        
        // Handle focus state
        if isFocused && nsView.window?.firstResponder != nsView && nsView.window?.firstResponder != nsView.currentEditor() {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    // Update appearance for dark theme only
    private func updateAppearance(_ textField: NSTextField) {
        // Always use dark theme colors
        textField.textColor = NSColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 1.0)
        
        // Set placeholder color for dark theme
        let placeholderColor = NSColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0)
        
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: placeholderColor,
            .font: NSFont.systemFont(ofSize: 14)
        ]
        
        textField.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: attributes
        )
    }
    
    // Configure soft cursor blinking
    private func configureSoftCursor(_ textField: NSTextField) {
        // Always use dark theme cursor color
        let cursorColor = NSColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 0.8)
        
        // Enable insertion point blinking with softer animation
        if let textView = textField.currentEditor() as? NSTextView {
            textView.insertionPointColor = cursorColor
        }
        
        // Set cursor to blink with softer timing
        DispatchQueue.main.async {
            if let fieldEditor = textField.window?.fieldEditor(false, for: textField) as? NSTextView {
                fieldEditor.insertionPointColor = cursorColor
            }
        }
    }
    
    class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: FocusableTextField
        var isUpdating = false
        
        init(_ parent: FocusableTextField) {
            self.parent = parent
        }
        
        func controlTextDidChange(_ obj: Notification) {
            if let textField = obj.object as? NSTextField {
                // Set flag to prevent updateNSView from overwriting during typing
                isUpdating = true
                // Update the binding with the complete text from the field
                parent.text = textField.stringValue
                isUpdating = false
            }
        }
        
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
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

struct OptimizedMarkdownBlock: Identifiable {
    let id = UUID()
    let type: OptimizedBlockType
    let content: String
}

enum OptimizedBlockType {
    case heading(level: Int)
    case paragraph
    case codeBlock(language: String)
    case listItem
    case blockquote
}

class ImmediateFocusTextField: NSTextField {
    var shouldSelectAllOnFocus = true
    
    override func becomeFirstResponder() -> Bool {
        // Immediately become first responder
        let result = super.becomeFirstResponder()
        if result && shouldSelectAllOnFocus && self.stringValue.isEmpty {
            // Only select all if the field is empty
            self.currentEditor()?.selectAll(nil)
        }
        return result
    }
    
    override var acceptsFirstResponder: Bool {
        return true
    }
    
    // Override to ensure no text length limitations
    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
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
            cell.lineBreakMode = .byClipping
        }
    }
}

struct OptimizedMarkdownBlockView: View {
    let block: OptimizedMarkdownBlock
    let theme: ThemeColors
    
    var body: some View {
        switch block.type {
        case .heading(let level):
            Text(block.content)
                .font(.system(size: headingSize(level), weight: .semibold))
                .foregroundColor(theme.accentPrimary)
                .padding(.vertical, 2)
                .textSelection(.enabled)
            
        case .paragraph:
            // Simple text rendering for better performance and consistency
            Text(cleanInlineMarkdown(block.content))
                .font(.system(size: 13))
                .foregroundColor(theme.primaryText)
                .lineSpacing(1)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            
        case .codeBlock(let language):
            // Use syntax highlighted code block for better visual appeal
            SyntaxHighlightedCodeBlock(
                code: block.content,
                language: language,
                theme: theme
            )
            
        case .listItem:
            HStack(alignment: .top, spacing: 6) {
                Text("•")
                    .font(.system(size: 13))
                    .foregroundColor(theme.secondaryText)
                    .frame(width: 16, alignment: .center)
                
                Text(block.content)
                    .font(.system(size: 13))
                    .foregroundColor(theme.primaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                
                Spacer(minLength: 0)
            }
            
        case .blockquote:
            HStack(spacing: 8) {
                Rectangle()
                    .fill(theme.border)
                    .frame(width: 3)
                
                Text(block.content)
                    .font(.system(size: 13).italic())
                    .foregroundColor(theme.secondaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                
                Spacer(minLength: 0)
            }
            .padding(.leading, 4)
        }
    }
    
    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 18
        case 2: return 16
        case 3: return 15
        default: return 14
        }
    }
}

extension OptimizedMarkdownBlockView {
    // Simple function to clean markdown symbols for better readability
    private func cleanInlineMarkdown(_ text: String) -> String {
        var cleanText = text
        
        // Remove bold markers (**text** -> text)
        cleanText = cleanText.replacingOccurrences(of: #"\*\*(.+?)\*\*"#, with: "$1", options: .regularExpression)
        
        // Remove italic markers (*text* -> text, but preserve single asterisks that might be actual content)
        cleanText = cleanText.replacingOccurrences(of: #"(?<!\*)\*([^*]+?)\*(?!\*)"#, with: "$1", options: .regularExpression)
        
        // Remove inline code markers (`code` -> code)
        cleanText = cleanText.replacingOccurrences(of: #"`([^`]+?)`"#, with: "$1", options: .regularExpression)
        
        return cleanText
    }
}

struct SyntaxHighlightedCodeBlock: View {
    let code: String
    let language: String
    let theme: ThemeColors
    
    @State private var highlightedCode: AttributedString = AttributedString("")
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Language label and copy button
            if !language.isEmpty {
                HStack {
                    Text(language.capitalized)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(theme.accentPrimary.opacity(0.1))
                        .cornerRadius(4)
                    
                    Spacer()
                    
                    Button(action: {
                        copyToClipboard(code)
                    }) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundColor(theme.secondaryText.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .help("Copy code")
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            
            // Highlighted code
            ScrollView(.horizontal, showsIndicators: false) {
                Text(highlightedCode)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, language.isEmpty ? 12 : 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.white.opacity(0.05))
        .cornerRadius(6)
        .onAppear {
            updateHighlighting()
        }
        .onChange(of: code) { _, _ in
            updateHighlighting()
        }
    }
    
    private func updateHighlighting() {
        // Perform highlighting
        highlightedCode = SimpleSyntaxHighlighter.highlightCode(code, language: language, theme: theme)
    }
    
    private func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}

struct SimpleSyntaxHighlighter {
    
    // Language detection and syntax highlighting
    static func highlightCode(_ code: String, language: String, theme: ThemeColors) -> AttributedString {
        var attributed = AttributedString(code)
        
        // Apply base monospace font and color
        attributed.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        attributed.foregroundColor = Color(red: 0.9, green: 0.9, blue: 0.9) // Light gray
        
        // Apply syntax highlighting based on detected language
        let detectedLanguage = detectLanguage(language.lowercased())
        
        switch detectedLanguage {
        case .swift:
            return highlightSwift(attributed, theme: theme)
        case .python:
            return highlightPython(attributed, theme: theme)
        case .javascript, .typescript:
            return highlightJavaScript(attributed, theme: theme)
        case .css:
            return highlightCSS(attributed, theme: theme)
        case .html, .xml:
            return highlightHTML(attributed, theme: theme)
        case .json:
            return highlightJSON(attributed, theme: theme)
        case .bash, .shell:
            return highlightBash(attributed, theme: theme)
        default:
            return highlightGeneric(attributed, theme: theme)
        }
    }
    
    // Language detection
    enum ProgrammingLanguage {
        case swift, python, javascript, typescript, css, html, xml, json, bash, shell, other
    }
    
    private static func detectLanguage(_ language: String) -> ProgrammingLanguage {
        switch language {
        case "swift": return .swift
        case "python", "py": return .python
        case "javascript", "js": return .javascript
        case "typescript", "ts": return .typescript
        case "css": return .css
        case "html", "htm": return .html
        case "xml": return .xml
        case "json": return .json
        case "bash", "sh": return .bash
        case "shell": return .shell
        default: return .other
        }
    }
    
    // MARK: - Language-specific highlighting
    
    private static func highlightSwift(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        // Swift keywords
        let keywords = [
            "import", "class", "struct", "enum", "protocol", "extension", "func", "var", "let",
            "if", "else", "for", "while", "switch", "case", "default", "break", "continue",
            "return", "private", "public", "internal", "static", "override", "init", "deinit",
            "self", "super", "true", "false", "nil", "@State", "@Binding", "@ObservedObject"
        ]
        
        result = highlightKeywords(result, keywords: keywords, color: Color(red: 1.0, green: 0.4, blue: 0.8))
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightComments(result, color: Color(red: 0.6, green: 0.6, blue: 0.6))
        result = highlightNumbers(result, color: Color(red: 0.7, green: 0.8, blue: 1.0))
        
        return result
    }
    
    private static func highlightPython(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        let keywords = [
            "def", "class", "import", "from", "as", "if", "elif", "else", "for", "while",
            "try", "except", "finally", "with", "return", "yield", "lambda", "and", "or", "not",
            "True", "False", "None", "self", "pass", "break", "continue", "global", "nonlocal"
        ]
        
        result = highlightKeywords(result, keywords: keywords, color: Color(red: 0.8, green: 0.5, blue: 1.0))
        result = highlightStrings(result, color: Color(red: 0.9, green: 0.9, blue: 0.5), patterns: ["\".*?\"", "'.*?'", "\"\"\"[\\s\\S]*?\"\"\""])
        result = highlightComments(result, color: Color(red: 0.5, green: 0.7, blue: 0.5), pattern: "#.*$")
        result = highlightNumbers(result, color: Color(red: 0.5, green: 0.8, blue: 1.0))
        
        return result
    }
    
    private static func highlightJavaScript(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        let keywords = [
            "function", "var", "let", "const", "if", "else", "for", "while", "do", "switch",
            "case", "default", "break", "continue", "return", "try", "catch", "finally",
            "class", "extends", "import", "export", "from", "new", "this", "super",
            "true", "false", "null", "undefined", "typeof", "instanceof"
        ]
        
        result = highlightKeywords(result, keywords: keywords, color: Color(red: 1.0, green: 0.5, blue: 0.7))
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightComments(result, color: Color(red: 0.6, green: 0.6, blue: 0.6))
        result = highlightNumbers(result, color: Color(red: 0.7, green: 0.8, blue: 1.0))
        
        return result
    }
    
    private static func highlightCSS(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        // CSS properties and values
        result = highlightPattern(result, pattern: "\\b[a-z-]+(?=\\s*:)", color: Color(red: 0.4, green: 0.8, blue: 1.0)) // Properties
        result = highlightPattern(result, pattern: "(?<=:)\\s*[^;]+(?=;)", color: Color(red: 0.6, green: 1.0, blue: 0.6)) // Values
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightComments(result, color: Color(red: 0.6, green: 0.6, blue: 0.6), pattern: "/\\*[\\s\\S]*?\\*/")
        
        return result
    }
    
    private static func highlightHTML(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        // HTML tags
        result = highlightPattern(result, pattern: "</?\\b[a-zA-Z][^>]*>", color: Color(red: 0.8, green: 0.5, blue: 1.0))
        result = highlightPattern(result, pattern: "\\b\\w+(?=\\s*=)", color: Color(red: 0.4, green: 0.8, blue: 1.0)) // Attributes
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightComments(result, color: Color(red: 0.6, green: 0.6, blue: 0.6), pattern: "<!--[\\s\\S]*?-->")
        
        return result
    }
    
    private static func highlightJSON(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        // JSON keys and values
        result = highlightPattern(result, pattern: "\"[^\"]*\"(?=\\s*:)", color: Color(red: 0.4, green: 0.8, blue: 1.0)) // Keys
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightPattern(result, pattern: "\\b(true|false|null)\\b", color: Color(red: 1.0, green: 0.4, blue: 0.8)) // Literals
        result = highlightNumbers(result, color: Color(red: 0.7, green: 0.8, blue: 1.0))
        
        return result
    }
    
    private static func highlightBash(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        let keywords = [
            "if", "then", "else", "elif", "fi", "for", "while", "do", "done", "case", "esac",
            "function", "return", "exit", "export", "alias", "source", "cd", "ls", "cp", "mv",
            "rm", "mkdir", "chmod", "chown", "grep", "awk", "sed", "sort", "uniq", "head", "tail"
        ]
        
        result = highlightKeywords(result, keywords: keywords, color: Color(red: 0.8, green: 0.5, blue: 1.0))
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightComments(result, color: Color(red: 0.5, green: 0.7, blue: 0.5), pattern: "#.*$")
        result = highlightPattern(result, pattern: "\\$\\w+", color: Color(red: 0.6, green: 1.0, blue: 0.6)) // Variables
        
        return result
    }
    
    private static func highlightGeneric(_ attributed: AttributedString, theme: ThemeColors) -> AttributedString {
        var result = attributed
        
        // Basic highlighting for unknown languages
        result = highlightStrings(result, color: Color(red: 1.0, green: 0.85, blue: 0.4))
        result = highlightComments(result, color: Color(red: 0.6, green: 0.6, blue: 0.6))
        result = highlightNumbers(result, color: Color(red: 0.7, green: 0.8, blue: 1.0))
        
        return result
    }
    
    // MARK: - Helper methods
    
    private static func highlightKeywords(_ attributed: AttributedString, keywords: [String], color: Color) -> AttributedString {
        var result = attributed
        let text = String(attributed.characters)
        
        for keyword in keywords {
            let pattern = "\\b\(NSRegularExpression.escapedPattern(for: keyword))\\b"
            result = highlightPattern(result, pattern: pattern, color: color)
        }
        
        return result
    }
    
    private static func highlightStrings(_ attributed: AttributedString, color: Color, patterns: [String] = ["\".*?\"", "'.*?'"]) -> AttributedString {
        var result = attributed
        
        for pattern in patterns {
            result = highlightPattern(result, pattern: pattern, color: color)
        }
        
        return result
    }
    
    private static func highlightComments(_ attributed: AttributedString, color: Color, pattern: String = "//.*$|/\\*[\\s\\S]*?\\*/") -> AttributedString {
        return highlightPattern(attributed, pattern: pattern, color: color)
    }
    
    private static func highlightNumbers(_ attributed: AttributedString, color: Color) -> AttributedString {
        return highlightPattern(attributed, pattern: "\\b\\d+(?:\\.\\d+)?\\b", color: color)
    }
    
    private static func highlightPattern(_ attributed: AttributedString, pattern: String, color: Color) -> AttributedString {
        var result = attributed
        let text = String(attributed.characters)
        
        do {
            let regex = try NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
            let range = NSRange(location: 0, length: text.utf16.count)
            let matches = regex.matches(in: text, options: [], range: range)
            
            // Apply highlighting to matches (in reverse order to avoid index shifts)
            for match in matches.reversed() {
                if let swiftRange = Range(match.range, in: text) {
                    let startIndex = AttributedString.Index(swiftRange.lowerBound, within: result)
                    let endIndex = AttributedString.Index(swiftRange.upperBound, within: result)
                    
                    if let startIdx = startIndex, let endIdx = endIndex {
                        result[startIdx..<endIdx].foregroundColor = color
                    }
                }
            }
        } catch {
            // If regex fails, return original
        }
        
        return result
    }
}

struct SimpleSkillSelector: View {
    @ObservedObject var appState: AppState
    let theme: ThemeColors
    
    var body: some View {
        Menu {
            ForEach(Skill.allSkills) { skill in
                Button(skill.name) {
                    appState.selectedSkill = skill
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(theme.skillAccent)
                    .frame(width: 12, height: 12)
                
                Text(appState.selectedSkill.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(theme.primaryText)
                    .lineLimit(1)
                
                Spacer()
                
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(theme.secondaryText)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(theme.tertiaryBackground.opacity(0.7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(theme.border.opacity(0.3), lineWidth: 0.7)
                    )
            )
        }
        .buttonStyle(.plain)
        .frame(width: 170, height: 34)
        .help("Select AI skill")
    }
}
