import AppKit
import Carbon

class ClipboardManager {
    static let shared = ClipboardManager()
    
    private init() {}
    
    func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
    
    func pasteFromClipboard() {
        // Simulate Cmd+V keypress
        let source = CGEventSource(stateID: .combinedSessionState)
        
        // Create key down event for 'v' key
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true) // 0x09 is 'V'
        keyDown?.flags = .maskCommand
        
        // Create key up event for 'v' key
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        keyUp?.flags = .maskCommand
        
        // Post the events
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
    
    func getClipboardContent() -> String? {
        let pasteboard = NSPasteboard.general
        return pasteboard.string(forType: .string)
    }
    
    // Alternative paste method using Accessibility API
    func pasteUsingAccessibility() {
        // Request accessibility permissions if needed
        requestAccessibilityPermissions()
        
        // Get the focused element
        guard let systemWideElement = AXUIElementCreateSystemWide() as AXUIElement? else { return }
        
        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(systemWideElement, kAXFocusedUIElementAttribute as CFString, &focusedElement)
        
        if result == .success,
           let element = focusedElement as! AXUIElement? {
            // Get clipboard content
            if let text = getClipboardContent() {
                // Set the value directly
                AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFTypeRef)
            }
        } else {
            // Fallback to simulated keypress
            pasteFromClipboard()
        }
    }
    
    private func requestAccessibilityPermissions() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        if !accessEnabled {
            print("Accessibility permissions required for paste functionality")
        }
    }
}
