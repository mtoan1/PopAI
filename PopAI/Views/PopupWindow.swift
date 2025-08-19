import SwiftUI
import AppKit

class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }
    override var acceptsFirstResponder: Bool { return true }
    
    override func resignKey() {
        super.resignKey()
        // Don't close the window when it loses key status
    }
    
    override func keyDown(with event: NSEvent) {
        // Pass key events to the content view
        super.keyDown(with: event)
    }
    
    // Immediately accept input
    override func becomeKey() {
        super.becomeKey()
        // Focus the first text field immediately
        self.recalculateKeyViewLoop()
    }
}

class PopupWindow: NSObject {
    private var window: FloatingPanel?
    private let appState: AppState
    private var hostingController: NSHostingController<MainPopupView>?
    private var contentSizeObserver: NSKeyValueObservation?
    private var isResizing = false
    private var lastAppState: (hasInput: Bool, isProcessing: Bool, hasResponse: Bool) = (false, false, false)
    
    // Window sizing constants
    private let windowWidth: CGFloat = 900
    private let minWindowHeight: CGFloat = 60
    private let maxWindowHeight: CGFloat = 960  // Increased by 60% for lengthy results (was 600)
    private let resizeAnimationDuration: TimeInterval = 0.25
    private let readyToHelpHeight: CGFloat = 120
    
    var isVisible: Bool {
        window?.isVisible ?? false
    }
    
    init(appState: AppState) {
        self.appState = appState
        super.init()
        setupWindow()
    }
    
    private func setupWindow() {
        let contentView = MainPopupView(appState: appState) { [weak self] in
            self?.hide()
        }
        
        hostingController = NSHostingController(rootView: contentView)
        hostingController?.view.setContentHuggingPriority(.defaultHigh, for: .vertical)
        hostingController?.view.setContentCompressionResistancePriority(.defaultHigh, for: .vertical)
        
        // Ensure the hosting controller updates properly with theme changes
        hostingController?.view.wantsLayer = true
        hostingController?.view.layer?.masksToBounds = false
        
        window = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 60),  // Increased width for long content
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        window?.level = .floating
        window?.isOpaque = false
        window?.backgroundColor = .clear
        window?.hasShadow = false  // Remove window shadow
        window?.contentViewController = hostingController
        window?.isMovableByWindowBackground = true
        window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        window?.acceptsMouseMovedEvents = true
        
        // Allow window to resize dynamically based on content
        window?.contentView?.wantsLayer = true
        window?.contentView?.layer?.masksToBounds = false
        
        // Make window resize with content
        if let contentView = window?.contentView {
            contentView.autoresizesSubviews = true
            contentView.autoresizingMask = [.width, .height]
        }
    }
    
    func show() {
        guard let window = window else { return }
        
        // If window is already visible, just bring it to front
        if window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            NotificationCenter.default.post(name: .focusTextField, object: nil)
            return
        }
        
        // Get the current screen (where mouse is located or main screen)
        let currentScreen = NSScreen.screens.first { screen in
            let mouseLocation = NSEvent.mouseLocation
            return screen.frame.contains(mouseLocation)
        } ?? NSScreen.main
        
        // Center window on the current screen
        if let screen = currentScreen {
            let screenFrame = screen.visibleFrame
            let windowWidth: CGFloat = 900  // Use consistent width
            let windowHeight: CGFloat = 60   // Start with minimal height
            
            let x = screenFrame.origin.x + (screenFrame.width - windowWidth) / 2
            let y = screenFrame.origin.y + (screenFrame.height - windowHeight) / 2 + 80 // Slightly above center
            
            // Set frame with explicit dimensions to ensure proper positioning
            let newFrame = NSRect(x: x, y: y, width: windowWidth, height: windowHeight)
            window.setFrame(newFrame, display: false)
        } else {
            // Fallback: center on main screen
            let mainScreen = NSScreen.main ?? NSScreen.screens.first!
            let screenFrame = mainScreen.visibleFrame
            let windowWidth: CGFloat = 900
            let windowHeight: CGFloat = 60
            
            let x = screenFrame.origin.x + (screenFrame.width - windowWidth) / 2
            let y = screenFrame.origin.y + (screenFrame.height - windowHeight) / 2 + 80
            
            window.setFrame(NSRect(x: x, y: y, width: windowWidth, height: windowHeight), display: false)
        }
        
        // Reset alpha for animation
        window.alphaValue = 0
        
        // Make window visible but transparent
        window.orderFront(nil)
        
        // Activate the app and make window key
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeKey()
        
        // Set first responder immediately
        if let contentView = window.contentView {
            window.makeFirstResponder(contentView)
        }
        
        // Signal the view to focus the text field
        NotificationCenter.default.post(name: .focusTextField, object: nil)
        
        // Fade in animation (non-blocking)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true
            window.animator().alphaValue = 1.0
        }
        
        // Start monitoring content size for smooth resizing
        startContentSizeMonitoring()
    }
    
    func hide() {
        guard let window = window, window.isVisible else { return }
        
        // Stop content monitoring
        stopContentSizeMonitoring()
        
        // Cancel any pending animations
        NSAnimationContext.current.completionHandler = nil
        
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true
            window.animator().alphaValue = 0.0
        }) {
            window.orderOut(nil)
            window.alphaValue = 0 // Reset for next show
            Task { @MainActor in
                self.appState.clearSession()
            }
        }
    }
    
    private func startContentSizeMonitoring() {
        guard hostingController != nil else { return }
        
        // Use a more stable monitoring approach with debouncing
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] timer in
            guard let self = self, let window = self.window, window.isVisible else {
                timer.invalidate()
                return
            }
            
            // Check app state and calculate size on main actor with debouncing
            Task { @MainActor in
                let idealSize = self.calculateIdealContentSize()
                let currentSize = window.frame.size
                
                // Less aggressive resize detection to prevent shaking - use larger threshold
                let heightDifference = abs(idealSize.height - currentSize.height)
                if !self.isResizing && heightDifference > 20 {
                    self.smoothResizeWindow(to: idealSize)
                }
            }
        }
    }
    
    private func stopContentSizeMonitoring() {
        contentSizeObserver?.invalidate()
        contentSizeObserver = nil
    }
    
    @MainActor
    private func calculateIdealContentSize() -> CGSize {
        // Simplified and more stable size calculation
        let hasAnyContent = appState.isProcessing ||
                           !appState.responseText.isEmpty ||
                           appState.errorMessage != nil ||
                           hasReadyToHelpContent()
        
        var targetHeight: CGFloat
        
        if hasAnyContent {
            // Use fixed heights based on content type to prevent oscillation
            // Increased heights by 60% for lengthy content
            let responseLength = appState.responseText.count
            
            if responseLength > 3000 {
                targetHeight = 850  // Very long content (increased from ~600)
            } else if responseLength > 2000 {
                targetHeight = 700  // Long content (increased from ~450)
            } else if responseLength > 1000 {
                targetHeight = 550  // Medium-long content (increased from 380)
            } else if responseLength > 500 {
                targetHeight = 420  // Medium content (increased from 280)
            } else if responseLength > 100 {
                targetHeight = 300  // Short content (increased from 200)
            } else if appState.isProcessing {
                targetHeight = 140
            } else if hasReadyToHelpContent() {
                targetHeight = 100  // More compact for Ready to Help
            } else {
                targetHeight = 120  // Default expanded size
            }
        } else {
            targetHeight = minWindowHeight  // Compact mode
        }
        
        // Ensure bounds and return stable size
        let constrainedHeight = max(minWindowHeight, min(maxWindowHeight, targetHeight))
        return CGSize(width: windowWidth, height: constrainedHeight)
    }
    
    @MainActor
    private func hasReadyToHelpContent() -> Bool {
        // Check if we should show Ready to Help based on input text state
        // This matches the logic in PopupView's showReadyToHelp state
        return !appState.inputText.isEmpty &&
               !appState.isProcessing &&
               appState.responseText.isEmpty &&
               appState.errorMessage == nil
    }
    
    private func smoothResizeWindow(to newSize: CGSize) {
        guard let window = window, !isResizing else { return }
        
        isResizing = true
        
        // Get the current screen where the window is located
        let currentScreen = NSScreen.screens.first { screen in
            return screen.frame.intersects(window.frame)
        } ?? NSScreen.main ?? NSScreen.screens.first!
        
        let screenFrame = currentScreen.visibleFrame
        
        // Calculate centered position on screen
        let centeredX = screenFrame.origin.x + (screenFrame.width - newSize.width) / 2
        let centeredY = screenFrame.origin.y + (screenFrame.height - newSize.height) / 2 + 80 // Slightly above center
        
        let newFrame = NSRect(
            x: centeredX,
            y: centeredY,
            width: newSize.width,
            height: newSize.height
        )
        
        // Ensure the window stays within screen bounds
        let adjustedFrame = constrainFrameToScreen(newFrame)
        
        // Animate the resize with high-quality spring-like curve
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = self.resizeAnimationDuration
            // Use a custom cubic bezier curve that mimics spring animation for smoother feel
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1.0)
            context.allowsImplicitAnimation = true
            
            window.animator().setFrame(adjustedFrame, display: true)
        }) {
            self.isResizing = false
        }
    }
    
    private func constrainFrameToScreen(_ frame: NSRect) -> NSRect {
        guard let screen = NSScreen.main else { return frame }
        
        let screenFrame = screen.visibleFrame
        var constrainedFrame = frame
        
        // Ensure the window doesn't go off the top or bottom of the screen
        if constrainedFrame.maxY > screenFrame.maxY {
            constrainedFrame.origin.y = screenFrame.maxY - constrainedFrame.height
        }
        
        if constrainedFrame.minY < screenFrame.minY {
            constrainedFrame.origin.y = screenFrame.minY
        }
        
        // Ensure the window doesn't go off the left or right of the screen
        if constrainedFrame.maxX > screenFrame.maxX {
            constrainedFrame.origin.x = screenFrame.maxX - constrainedFrame.width
        }
        
        if constrainedFrame.minX < screenFrame.minX {
            constrainedFrame.origin.x = screenFrame.minX
        }
        
        return constrainedFrame
    }
}

extension Notification.Name {
    static let focusTextField = Notification.Name("focusTextField")
    static let closeAllDropdowns = Notification.Name("closeAllDropdowns")
}
