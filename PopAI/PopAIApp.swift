import SwiftUI
import AppKit

@main
struct PopAIApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarItem: NSStatusItem!
    private var popupWindow: PopupWindow?
    private var miniPopup: MiniPopup?
    private var settingsWindow: SettingsWindow?
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    private var compactTranslateEventMonitor: Any?
    private var appState: AppState!
    private var accessibilityPermissionTimer: Timer?
    private var lastAccessibilityAlertTime: TimeInterval = 0
    private var shortcutConfiguration = KeyboardShortcutConfiguration.shared
    private var shortcutChangeObserver: Any?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Configure app to run as agent (no dock icon)
        NSApp.setActivationPolicy(.accessory)
        
        // Initialize AppState synchronously on main thread to prevent race conditions
        if Thread.isMainThread {
            self.appState = AppState()
            
            // Setup status bar
            setupStatusBar()
            
            // Setup global hotkey
            setupGlobalHotkey()
            
            // Check for API key on first launch
            checkFirstLaunch()
            
            // Listen for shortcut changes
            setupShortcutChangeObserver()
        } else {
            DispatchQueue.main.sync {
                self.appState = AppState()
                
                // Setup status bar
                setupStatusBar()
                
                // Setup global hotkey
                setupGlobalHotkey()
                
                // Check for API key on first launch
                checkFirstLaunch()
            }
        }
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        // Clean up event monitors
        if let monitor = globalEventMonitor {
            NSEvent.removeMonitor(monitor)
            globalEventMonitor = nil
        }
        
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
            localEventMonitor = nil
        }
        
        // Clean up timer
        accessibilityPermissionTimer?.invalidate()
        accessibilityPermissionTimer = nil
        
        // Clean up shortcut observer
        if let observer = shortcutChangeObserver {
            NotificationCenter.default.removeObserver(observer)
            shortcutChangeObserver = nil
        }
    }
    
    private func setupStatusBar() {
    // Helper: extract keyEquivalent string for menu (letters or space)
    func keyEquivalentString(for shortcut: KeyboardShortcut) -> String {
        if shortcut.keyCode == KeyboardShortcut.keyCodes["Space"] { return " " }
        if let keyName = KeyboardShortcut.keyCodes.first(where: { $0.value == shortcut.keyCode })?.key, keyName.count == 1 {
            return keyName.lowercased()
        }
        return ""
    }
    // Helper: map NSEvent.ModifierFlags for menu
    func modifierFlagsForMenu(for shortcut: KeyboardShortcut) -> NSEvent.ModifierFlags {
        var result: NSEvent.ModifierFlags = []
        if shortcut.modifiers.contains(.command) { result.insert(.command) }
        if shortcut.modifiers.contains(.option) { result.insert(.option) }
        if shortcut.modifiers.contains(.control) { result.insert(.control) }
        if shortcut.modifiers.contains(.shift) { result.insert(.shift) }
        return result
    }
        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusBarItem.button {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Mimo AI")
            button.action = #selector(statusBarButtonClicked)
            button.target = self
        }
        
        // Create menu
        let menu = NSMenu()

        // Main popup shortcut
        let mainShortcut = shortcutConfiguration.mainPopupShortcut
        let mainMenuItem = NSMenuItem(title: "Show Mimo AI", action: #selector(showPopup), keyEquivalent: keyEquivalentString(for: mainShortcut))
        mainMenuItem.keyEquivalentModifierMask = modifierFlagsForMenu(for: mainShortcut)
        menu.addItem(mainMenuItem)

        // Compact translate shortcut
        let compactShortcut = shortcutConfiguration.compactTranslateShortcut
        let translateMenuItem = NSMenuItem(title: "Quick Translate", action: #selector(showCompactTranslate), keyEquivalent: keyEquivalentString(for: compactShortcut))
        translateMenuItem.keyEquivalentModifierMask = modifierFlagsForMenu(for: compactShortcut)
        menu.addItem(translateMenuItem)
        
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        
        statusBarItem.menu = menu
    }
    
    private func setupGlobalHotkey() {
        // Setup local event monitor first (always works)
        setupLocalEventMonitor()
        
        // Setup global event monitor (requires accessibility permissions)
        setupGlobalEventMonitor()
        
        // Start periodic check for accessibility permissions
        startAccessibilityPermissionCheck()
    }
    
    private func setupLocalEventMonitor() {
        // Remove existing local monitor
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        
        // Monitor local events when app is active (doesn't require accessibility)
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            
            // Check for ESC key to hide all windows
            if event.keyCode == 53 { // ESC key
                if self.popupWindow?.isVisible == true || self.miniPopup?.isVisible == true {
                    self.hideAllWindows()
                    return nil
                }
            }
            
            // Check for main popup shortcut
            if self.shortcutConfiguration.mainPopupShortcut.matches(event: event) {
                DispatchQueue.main.async {
                    self.togglePopup()
                }
                return nil // Consume the event
            }
            
            // Check for compact translate shortcut
            if self.shortcutConfiguration.compactTranslateShortcut.matches(event: event) {
                DispatchQueue.main.async {
                    self.toggleCompactTranslate()
                }
                return nil // Consume the event
            }
            
            return event
        }
    }
    
    private func setupGlobalEventMonitor() {
        // Remove existing global monitor
        if let monitor = globalEventMonitor {
            NSEvent.removeMonitor(monitor)
            globalEventMonitor = nil
        }
        
        // Check accessibility permissions without showing prompt initially
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary
        let accessibilityEnabled = AXIsProcessTrustedWithOptions(options)
        
        if accessibilityEnabled {
            // Monitor for customizable shortcuts globally
            globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self = self else { return }
                
                // Check for main popup shortcut
                if self.shortcutConfiguration.mainPopupShortcut.matches(event: event) {
                    DispatchQueue.main.async {
                        self.togglePopup()
                    }
                }
                
                // Check for compact translate shortcut
                if self.shortcutConfiguration.compactTranslateShortcut.matches(event: event) {
                    DispatchQueue.main.async {
                        self.toggleCompactTranslate()
                    }
                }
            }
        }
    }
    
    private func startAccessibilityPermissionCheck() {
        // Check every 2 seconds if permissions were granted
        accessibilityPermissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.checkAndSetupGlobalShortcut()
        }
    }
    
    private func checkAndSetupGlobalShortcut() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary
        let accessibilityEnabled = AXIsProcessTrustedWithOptions(options)
        
        if accessibilityEnabled && globalEventMonitor == nil {
            // Permissions granted, setup global monitor
            setupGlobalEventMonitor()
            
            // Stop the timer since we have permissions now
            accessibilityPermissionTimer?.invalidate()
            accessibilityPermissionTimer = nil
        } else if !accessibilityEnabled && globalEventMonitor == nil {
            // Show alert only once every 30 seconds to avoid spam
            let currentTime = Date().timeIntervalSince1970
            if currentTime - lastAccessibilityAlertTime > 30 {
                lastAccessibilityAlertTime = currentTime
                DispatchQueue.main.async { [weak self] in
                    self?.showAccessibilityAlert()
                }
            }
        }
    }
    
    private func checkFirstLaunch() {
        // Check if any provider has an API key configured
        let hasAnyAPIKey = APIKeyManagerOptimized.shared.getConfiguredProviders().count > 0
        
        if !hasAnyAPIKey {
            // Show notification instead of welcome dialog
            DispatchQueue.main.async {
                self.showNoAPIKeyNotification()
            }
        }
    }
    
    @objc private func statusBarButtonClicked() {
        // Left click shows menu, right click toggles popup
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            togglePopup()
        }
    }
    
    @objc private func showPopup() {
        // Ensure we have a window instance
        if popupWindow == nil {
            popupWindow = PopupWindow(appState: appState)
        }
        
        // Always show (doesn't toggle)
        if !popupWindow!.isVisible {
            popupWindow!.show()
        }
    }
    
    @objc private func showSettings() {
        // Create settings window if it doesn't exist
        if settingsWindow == nil {
            settingsWindow = SettingsWindow(appState: appState)
        }
        settingsWindow?.show()
    }
    
    private func togglePopup() {
        // Ensure we have a window instance
        if popupWindow == nil {
            popupWindow = PopupWindow(appState: appState)
        }
        
        // Toggle visibility
        if popupWindow!.isVisible {
            popupWindow!.hide()
        } else {
            popupWindow!.show()
        }
    }
    
    private func createAndShowPopup() {
        // Ensure we have a window instance
        if popupWindow == nil {
            popupWindow = PopupWindow(appState: appState)
        }
        // Show the window
        popupWindow!.show()
    }
    
    private func showNoAPIKeyNotification() {
        // Send a user notification instead of showing a modal dialog
        let notification = NSUserNotification()
        notification.title = "Mimo AI"
        notification.informativeText = "API keys need to be configured in Settings before the app can be used. Click the menu bar icon and select Settings."
        notification.soundName = NSUserNotificationDefaultSoundName
        
        // Show the notification
        NSUserNotificationCenter.default.deliver(notification)
        
        print("📝 No API keys configured - notification sent to user")
    }
    
    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = "To use the global Option+Space shortcut, please grant accessibility permissions to Mimo AI in System Settings > Privacy & Security > Accessibility.\n\nYou can still use Mimo AI from the menu bar."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "OK")
        
        if alert.runModal() == .alertFirstButtonReturn {
            // Open System Settings to Accessibility
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }
    
    @objc private func showCompactTranslate() {
        // Ensure we have a compact translate window instance
        if miniPopup == nil {
            Task { @MainActor in miniPopup = MiniPopup(appState: await AppState()) }
        }
        
        // Always show the compact translate window using Task to handle MainActor
        Task { @MainActor in
            miniPopup!.show()
        }
    }
    
    private func toggleCompactTranslate() {
        // Ensure we have a compact translate window instance
        if miniPopup == nil {
            Task { @MainActor in miniPopup = MiniPopup(appState: await AppState()) }
        }
        
        // Toggle visibility
        Task { @MainActor in
            if miniPopup!.isVisible {
                miniPopup!.hide()
            } else {
                miniPopup!.show()
            }
        }
    }
    
    private func hideAllWindows() {
        // Hide main popup if visible
        if popupWindow?.isVisible == true {
            popupWindow?.hide()
        }
        
        // Hide compact translate if visible
        if miniPopup?.isVisible == true {
            miniPopup?.hide()
        }
    }
    
    private func setupShortcutChangeObserver() {
        // Listen for shortcut configuration changes
        shortcutChangeObserver = NotificationCenter.default.addObserver(
            forName: .keyboardShortcutsChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Re-setup event monitors with new shortcuts
            self?.setupLocalEventMonitor()
            self?.setupGlobalEventMonitor()
            // Rebuild status bar menu to reflect shortcut changes
            self?.setupStatusBar()
        }
    }
}
