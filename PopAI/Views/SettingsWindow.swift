import SwiftUI
import AppKit

class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var hostingController: NSHostingController<SettingsView>?
    private let appState: AppState
    
    init(appState: AppState) {
        self.appState = appState
        super.init()
    }
    
    func show() {
        // If window already exists and is visible, just bring it to front
        if let existingWindow = window, existingWindow.isVisible {
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        // Create settings view with proper closure handling
        let settingsView = SettingsView(appState: appState) { [weak self] in
            self?.closeWindow()
        }
        
        // Create and retain hosting controller
        hostingController = NSHostingController(rootView: settingsView)
        
        // Create window if it doesn't exist
        if window == nil {
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 600, height: 500),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            
            window?.title = "Mimo AI Settings"
            window?.delegate = self
            window?.isReleasedWhenClosed = false // Important: prevent auto-release
        }
        
        window?.contentViewController = hostingController
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    private func closeWindow() {
        window?.close()
    }
    
    // NSWindowDelegate methods
    func windowWillClose(_ notification: Notification) {
        // Clean up when window is closing
        hostingController = nil
    }
}

struct SettingsHeader: View {
    var body: some View {
        HStack {
            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundColor(Color(hex: "FF00FF"))
            
            Text("Mimo AI Settings")
                .font(.title2)
                .fontWeight(.semibold)
            
            Spacer()
        }
        .padding()
        .background(Color(NSColor.windowBackgroundColor))
    }
}
